//
//  RankingServiceTests.swift
//  RoadTripAppTests
//

import CoreLocation
import MapKit
import Testing
@testable import RoadTripApp

// A place with only what ranking reads. `hasFacts: false` means the reviews service had no match.
private func candidate(_ name: String, detour: Int? = 5, milesAhead: Double = 10,
                       rating: Double? = nil, categories: [String] = [],
                       isOpenNow: Bool? = true, hasDriveThru: Bool? = nil,
                       hasFacts: Bool = true, latitude: Double = 35.9) -> Recommendation {
    Recommendation(
        place: Place(id: name, name: name, category: .restaurant,
                     coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: -79.0)),
        routeFit: detour.map { RouteFit(detourMinutes: $0, milesAhead: milesAhead) },
        facts: hasFacts ? PlaceFacts(foursquareID: "fsq-\(name)", rating: rating, isOpenNow: isOpenNow,
                                     hasDriveThru: hasDriveThru, categories: categories) : nil)
}

// Chip-like by default: the search is the category's own, so no place earns `asked` points.
private func alongRoute(maxDetour: Int = 10, mustHaves: [MustHave] = [], preferences: [String] = [],
                        query: String = "restaurant") -> SearchIntent {
    SearchIntent(query: query, category: .restaurant, scope: .alongRoute(maxDetourMinutes: maxDetour, avoidTolls: false),
                 preferences: preferences, mustHaves: mustHaves)
}

private let nearHere = SearchIntent(
    query: "restaurant", category: .restaurant,
    scope: .near(MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 35.9, longitude: -79.0),
                                    latitudinalMeters: 5000, longitudinalMeters: 5000)),
    preferences: [])

private func rank(_ candidates: [Recommendation], _ intent: SearchIntent = alongRoute(),
                  settings: UserSettings = UserSettings(), feedback: [PlaceFeedback] = []) -> [RankedPlace] {
    RankingService().rank(candidates, intent: intent, settings: settings, feedback: feedback)
}

// All of a place's points of one kind (taste can have two parts).
private func points(_ place: RankedPlace?, _ kind: ScorePart.Kind) -> Double {
    place?.parts.filter { $0.kind == kind }.reduce(0) { $0 + $1.points } ?? 0
}

private func isClose(_ a: Double?, _ b: Double) -> Bool { a.map { abs($0 - b) < 0.0001 } ?? false }

struct RankingServiceTests {
    // MARK: Matching

    @Test func wordsFoldCaseAccentsAndPunctuation() {
        #expect(RankingService.words("Chick-fil-A – Eastgate") == ["chick", "fil", "a", "eastgate"])
        #expect(RankingService.words("McDonald’s Café") == ["mcdonalds", "cafe"])
        #expect(RankingService.words(" – ").isEmpty)
    }

    @Test func otherSpellingsOfAFoodMatch() {
        for name in ["Hursey's Bar-B-Q", "Barbecue Barn", "Barbeque King", "Bar-B-Que Pit", "Smoky BBQ"] {
            let texts = [RankingService.words(name)]
            #expect(RankingService.matches("bbq", in: texts), "\(name)")
            #expect(RankingService.matches("Barbecue", in: texts), "\(name)")
        }
        // Only the whole phrase: "bar" and "q" aren't spellings of bbq.
        #expect(!RankingService.matches("bbq", in: [RankingService.words("Bar Louie")]))
        #expect(!RankingService.matches("bbq", in: [RankingService.words("Q Bar")]))
    }

    @Test func chainNameDropsTheLocation() {
        #expect(RankingService.chainName("Chick-fil-A – Eastgate") == "chick fil a")
        #expect(RankingService.chainName("Shell - East Franklin") == "shell")
        #expect(RankingService.chainName("Chick-fil-A") == "chick fil a")
        #expect(RankingService.chainName("Time-Out") == "time out")
    }

    // MARK: Rule 1: removed

    @Test func neverReturnsAPlaceOverTheDetourLimit() {
        let ranked = rank([candidate("A", detour: 0), candidate("B", detour: 9), candidate("C", detour: 10),
                           candidate("D", detour: 11), candidate("E", detour: 45)],
                          alongRoute(maxDetour: 10))
        #expect(Set(ranked.map(\.id)) == ["A", "B", "C"])
        #expect(ranked.allSatisfy { ($0.recommendation.routeFit?.detourMinutes ?? 0) <= 10 })
    }

    @Test func anExplicitNoOnAMustHaveIsRemoved() {
        let ranked = rank([candidate("No", hasDriveThru: false), candidate("Yes", hasDriveThru: true)],
                          alongRoute(mustHaves: [.driveThru]))
        #expect(ranked.map(\.id) == ["Yes"])
    }

    @Test func closedNowIsRemovedEvenWithoutAnOpenNowMustHave() {
        let ranked = rank([candidate("Closed", isOpenNow: false), candidate("Unknown hours", isOpenNow: nil)])
        #expect(ranked.map(\.id) == ["Unknown hours"])
    }

    @Test func avoidWordsRemoveByNameOrCategoryButNotBySubstring() {
        let ranked = rank([candidate("Starbucks – Franklin St"),
                           candidate("Joe's", categories: ["Coffee Shop"]),
                           candidate("Starlight Diner", categories: ["Diner"])],
                          settings: UserSettings(avoid: ["Starbucks", "coffee shop", "Star"]))
        #expect(ranked.map(\.id) == ["Starlight Diner"])
    }

    @Test func avoidDoesNotHideWhatYouAskedFor() {
        let asked = SearchIntent(query: "Starbucks latte", category: nil,
                                 scope: .alongRoute(maxDetourMinutes: 10, avoidTolls: false), preferences: [])
        let ranked = rank([candidate("Starbucks – Franklin St"), candidate("Joe's", categories: ["Coffee Shop"])], asked,
                          settings: UserSettings(avoid: ["Starbucks", "coffee shop"]))
        #expect(ranked.map(\.id) == ["Starbucks – Franklin St"])   // still avoids what you didn't ask for
    }

    // A dislike pushes the place down instead of removing it, so a disliked gas station still shows
    // when it's the only one. Even a 10/10 place right on the road goes after a weak one.
    @Test func aDislikeMovesOnlyThatPlaceToTheBottom() {
        let disliked = candidate("Waffle Stop – Exit 12", detour: 0, rating: 10)
        let ranked = rank([disliked, candidate("Waffle Stop – Exit 40", detour: 10), candidate("Joe's", detour: 9)],
                          feedback: [PlaceFeedback(place: disliked.place, liked: false)])
        #expect(ranked.map(\.id) == ["Joe's", "Waffle Stop – Exit 40", "Waffle Stop – Exit 12"])
        #expect(ranked.last?.isDisliked == true)
        #expect(isClose(points(ranked.last, .history), RankingService.Points.disliked))
        #expect(points(ranked[1], .history) == 0)   // another location of the chain isn't touched
        #expect(ranked.last?.reason == "You disliked it")
    }

    @Test func aDislikedPlaceStillShowsWhenItsTheOnlyOne() {
        let only = candidate("Sheetz – Exit 50")
        let ranked = rank([only], feedback: [PlaceFeedback(place: only.place, liked: false)])
        #expect(ranked.map(\.id) == ["Sheetz – Exit 50"])
    }

    // MARK: Rule 2: points

    @Test func ratingAndDetourAreLinear() {
        let place = rank([candidate("A", detour: 6, rating: 9.0)], alongRoute(maxDetour: 10)).first
        #expect(isClose(points(place, .rating), 27))
        #expect(isClose(points(place, .detour), 10))
        #expect(isClose(place?.score, 37))
        #expect(place?.parts.map(\.detail) == ["9.0/10", "6 min"])
    }

    @Test func zeroMinutesGetsFullDetourPointsAndTheLimitGetsNone() {
        let ranked = rank([candidate("On route", detour: 0), candidate("At limit", detour: 10)], alongRoute(maxDetour: 10))
        #expect(points(ranked.first { $0.id == "On route" }, .detour) == 25)
        #expect(points(ranked.first { $0.id == "At limit" }, .detour) == 0)
    }

    @Test func aMissingRatingScoresANeutral15() {
        let ranked = rank([candidate("No rating", detour: nil), candidate("No facts", detour: nil, hasFacts: false)],
                          nearHere)
        #expect(ranked.count == 2)
        for place in ranked {
            #expect(points(place, .rating) == 15)
            #expect(place.parts.first?.detail == "no rating")
        }
    }

    @Test func aNearbyTieGoesToThePlaceNearestTheMiddleOfTheMap() {
        // nearHere is centered on 35.9, -79.0.
        let ranked = rank([candidate("A far", detour: nil, rating: 8, latitude: 35.95),
                           candidate("Z near", detour: nil, rating: 8, latitude: 35.901)], nearHere)
        #expect(ranked.map(\.id) == ["Z near", "A far"])
    }

    @Test func aNearSearchHasNoDetourPartAndTiesGoByID() {
        let ranked = rank([candidate("B", detour: nil, rating: 8), candidate("A", detour: nil, rating: 8)], nearHere)
        #expect(ranked.map(\.id) == ["A", "B"])
        #expect(ranked.allSatisfy { place in !place.parts.contains { $0.kind == .detour } })
        #expect(isClose(ranked.first?.score, 24))
    }

    @Test func anUnconfirmedMustHaveLosesTenPoints() {
        let intent = alongRoute(mustHaves: [.driveThru])
        let confirmed = rank([candidate("A", rating: 9, hasDriveThru: true)], intent).first
        let unconfirmed = rank([candidate("A", rating: 9, hasDriveThru: nil)], intent).first
        #expect(isClose((confirmed?.score ?? 0) - (unconfirmed?.score ?? 0), 10))
        #expect(unconfirmed?.parts.last == ScorePart(kind: .unconfirmed, points: -10, detail: "Drive-thru"))
    }

    @Test func noFactsLeavesEveryMustHaveUnconfirmedOnce() {
        let place = rank([candidate("A", hasFacts: false)], alongRoute(mustHaves: [.openNow, .driveThru, .openNow])).first
        #expect(place?.parts.filter { $0.kind == .unconfirmed }.map(\.detail) == ["Drive-thru", "Open now"])
    }

    @Test func aFavoriteMatchesByNameAndCategoryButNotBySubstring() {
        let ranked = rank([candidate("Thai Palace"),
                           candidate("Bangkok Garden", categories: ["Thai Restaurant"]),
                           candidate("Thailand Tires", categories: ["Auto Shop"])],
                          settings: UserSettings(favorites: ["thai"]))
        let taste = Dictionary(uniqueKeysWithValues: ranked.map { ($0.id, points($0, .taste)) })
        #expect(taste == ["Thai Palace": 10, "Bangkok Garden": 10, "Thailand Tires": 0])
    }

    @Test func matchingIgnoresCaseAccentsAndPunctuation() {
        let ranked = rank([candidate("Café Luna"), candidate("Chick-fil-A – Eastgate"), candidate("McDonald's")],
                          settings: UserSettings(favorites: ["CAFE", "chick fil a", "McDonalds"]))
        #expect(ranked.count == 3)
        #expect(ranked.allSatisfy { points($0, .taste) == 10 })
    }

    @Test func preferencesMatchLikeFavoritesAndAddUp() {
        let place = rank([candidate("Smoky Pig", categories: ["BBQ Joint"])],
                         alongRoute(preferences: ["date night", "bbq"]),
                         settings: UserSettings(favorites: ["BBQ"])).first
        #expect(place?.parts.filter { $0.kind == .taste } == [
            ScorePart(kind: .taste, points: 10, detail: "BBQ"),
            ScorePart(kind: .taste, points: 10, detail: "bbq")])
    }

    @Test func aThumbsUpGives15HereAnd5AtTheChainsOtherLocations() {
        let eastgate = Recommendation.samples[3]   // 👍 in PlaceFeedback.samples
        let ranked = rank([eastgate, candidate("Chick-fil-A – Hillsborough"), candidate("Chick-fil-A"),
                           candidate("Chick-n-Go")],
                          feedback: PlaceFeedback.samples)
        let history = Dictionary(uniqueKeysWithValues: ranked.map { ($0.id, points($0, .history)) })
        #expect(history == [eastgate.id: 15, "Chick-fil-A – Hillsborough": 5, "Chick-fil-A": 5, "Chick-n-Go": 0])
    }

    @Test func aVisitWithoutThumbsAddsNothing() {
        let timeOut = Recommendation.samples[1]    // visited, no thumbs, in PlaceFeedback.samples
        let place = rank([timeOut], feedback: PlaceFeedback.samples).first
        #expect(place?.parts.contains { $0.kind == .history } == false)
    }

    @Test func scoresStayBetween0And100() {
        let best = candidate("Best BBQ", detour: 0, rating: 10, categories: ["BBQ Joint"], hasDriveThru: true)
        let ranked = rank([best,
                           candidate("Worst", detour: 10, rating: 0, isOpenNow: nil),
                           candidate("Bad data", rating: 14)],
                          alongRoute(mustHaves: [.driveThru, .openNow], preferences: ["bbq"]),
                          settings: UserSettings(favorites: ["Best"]),
                          feedback: [PlaceFeedback(place: best.place, liked: true)])
        #expect(ranked.allSatisfy { (0...100).contains($0.score) })
        #expect(ranked.first { $0.id == "Best BBQ" }?.score == 90)   // the most the table allows today
        #expect(ranked.first { $0.id == "Worst" }?.score == 0)      // -20 before clamping
        #expect(points(ranked.first { $0.id == "Bad data" }, .rating) == 30)
    }

    // MARK: Rule 3: order

    @Test func sortsByScoreThenMilesAheadThenID() {
        let ranked = rank([candidate("Far", milesAhead: 20, rating: 8),
                           candidate("B", milesAhead: 5, rating: 8),
                           candidate("A", milesAhead: 5, rating: 8),
                           candidate("Best", milesAhead: 40, rating: 9)])
        #expect(ranked.map(\.id) == ["Best", "A", "B", "Far"])
    }

    @Test func theSameInputGivesTheSameOrderEveryRun() {
        let candidates = [candidate("C", milesAhead: 5, rating: 8), candidate("A", milesAhead: 5, rating: 8),
                          candidate("B", milesAhead: 5, rating: 8), candidate("D", milesAhead: 2, rating: 8),
                          candidate("E", detour: nil, rating: 8), candidate("F", detour: 3, rating: 7)]
        let expected = ["F", "D", "A", "B", "C", "E"]
        let reorderings = [candidates, candidates.reversed(),
                           Array(candidates[2...] + candidates[..<2]), Array(candidates[4...] + candidates[..<4])]
        for input in reorderings {
            #expect(rank(input).map(\.id) == expected)
        }
    }

    @Test func samplesRankAsExpected() {
        // Chick-fil-A: 9.1 (27.3) + 4 min (15) + thumbs up (15) = 57.3
        // Time-Out: 8.6 (25.8) + 2 min (20) = 45.8, visited without thumbs
        // Shell: no rating (15) + 3 min (17.5) = 32.5
        // Starbucks: closed now, so removed (a thumbs down alone would only move it last)
        let ranked = rank(Recommendation.samples, feedback: PlaceFeedback.samples)
        #expect(ranked.map(\.recommendation.place.name) == ["Chick-fil-A – Eastgate", "Time-Out", "Shell – East Franklin"])
        #expect(ranked.map { ($0.score * 10).rounded() / 10 } == [57.3, 45.8, 32.5])
    }

    // MARK: What you asked for

    // The Asheville trip: "bbq lunch on the way, under 10 minutes" ranked the only BBQ place third.
    @Test func thePlaceThatServesWhatYouAskedForRanksFirst() {
        let ranked = rank([candidate("Burlington Food Truck Rodeo", detour: 4, hasFacts: false),
                           candidate("Logan's Roadhouse", detour: 9, rating: 7.9, categories: ["Steakhouse"]),
                           candidate("Hursey's Bar-B-Q", detour: 9, rating: 7.6, categories: ["BBQ Joint"])],
                          alongRoute(query: "bbq"))
        #expect(ranked.first?.recommendation.place.name == "Hursey's Bar-B-Q")
        #expect(isClose(ranked.first?.score, 22.8 + 2.5 + RankingService.Points.asked))   // 45.3
        #expect(ranked.first?.parts.contains(ScorePart(kind: .asked, points: RankingService.Points.asked, detail: "bbq")) == true)
        #expect(ranked.dropFirst().allSatisfy { points($0, .asked) == 0 })
    }

    // No Foursquare facts, so only the name can match.
    @Test func anotherSpellingInTheNameEarnsAskedPoints() {
        let ranked = rank([candidate("Hursey's Bar-B-Q", hasFacts: false), candidate("Barbeque King", hasFacts: false),
                           candidate("Bar Louie", hasFacts: false)],
                          alongRoute(query: "bbq"))
        #expect(ranked.map { points($0, .asked) } == [RankingService.Points.asked, RankingService.Points.asked, 0])
        #expect(ranked.first?.parts.contains { $0.kind == .asked && $0.detail == "bbq" } == true)   // what you typed
    }

    @Test func barbecueFindsABBQJoint() {
        let place = rank([candidate("Smoky Pig", categories: ["BBQ Joint"])], alongRoute(query: "barbecue")).first
        #expect(points(place, .asked) == RankingService.Points.asked)
    }

    @Test func favoritesAndAvoidUseOtherSpellingsToo() {
        let liked = rank([candidate("Hursey's Bar-B-Q", hasFacts: false)], settings: UserSettings(favorites: ["BBQ"])).first
        #expect(points(liked, .taste) == RankingService.Points.favorite)
        let avoided = rank([candidate("Barbecue Barn", hasFacts: false), candidate("Mama Dip's")],
                           settings: UserSettings(avoid: ["bbq"]))
        #expect(avoided.map(\.id) == ["Mama Dip's"])
    }

    @Test func aChipEarnsNoAskedPoints() {
        let place = rank([candidate("Mama Dip's Restaurant", categories: ["Southern Food Restaurant"])]).first
        #expect(points(place, .asked) == 0)
    }

    @Test func askedPointsAreNotAReason() {
        let place = rank([candidate("Smoky Pig", categories: ["BBQ Joint"])], alongRoute(query: "bbq")).first
        #expect(points(place, .asked) == RankingService.Points.asked)
        #expect(place?.fallbackReason == nil)   // the summary already says "bbq"
    }

    // MARK: Fallback reason

    @Test func fallbackReasonLeavesOutWhatTheCardShows() {
        let ranked = rank(Recommendation.samples, feedback: PlaceFeedback.samples)
        let reasons = Dictionary(uniqueKeysWithValues: ranked.map { ($0.recommendation.place.name, $0.fallbackReason ?? "") })
        #expect(reasons["Chick-fil-A – Eastgate"] == "You liked it")   // not its rating or detour; the card has both
        #expect(reasons["Time-Out"] == "")                               // nothing but rating and detour: the address shows
        #expect(reasons["Shell – East Franklin"] == "")
    }

    @Test func fallbackReasonPutsTheBiggerTasteOrHistoryPartFirst() {
        let place = rank([candidate("Smoky Pig – Durham", detour: 0, categories: ["BBQ Joint"])],
                         alongRoute(preferences: ["date night", "smoky"]),
                         settings: UserSettings(favorites: ["BBQ"]),
                         feedback: [PlaceFeedback(place: candidate("Smoky Pig – Raleigh").place, liked: true)]).first
        // Favorite and preference tie at 10, so the favorite (listed first) wins; liked chain is only 5.
        #expect(place?.fallbackReason == "Matches BBQ · matches smoky")
        let nothing = rank([candidate("A", detour: 10)], alongRoute(mustHaves: [.driveThru])).first
        #expect(nothing?.fallbackReason == nil)
    }
}

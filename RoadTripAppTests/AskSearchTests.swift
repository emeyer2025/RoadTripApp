//
//  AskSearchTests.swift
//  RoadTripAppTests
//

import FoundationModels
import MapKit
import Testing
@testable import RoadTripApp

private let alongRoute = SearchScope.alongRoute(maxDetourMinutes: 10, avoidTolls: false)
private let nearby = SearchScope.near(MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 35.9, longitude: -79.0),
                                                         latitudinalMeters: 5_000, longitudinalMeters: 5_000))

private func maxDetour(_ intent: SearchIntent) -> Int? {
    if case .alongRoute(let minutes, _) = intent.scope { minutes } else { nil }
}

// One ask and what the keyword rules alone should make of it. `detour` nil means the settings' 10.
struct AskCase: Sendable, CustomTestStringConvertible {
    let ask: String
    let category: PlaceCategory?
    let search: String
    var mustHaves: [MustHave] = []
    var detour: Int? = nil

    var testDescription: String { ask }
}

let twentyAsks: [AskCase] = [
    AskCase(ask: "vibey date-night restaurant under 10 min out of the way", category: .restaurant, search: "restaurant", detour: 10),
    AskCase(ask: "find me a food stop on the way", category: .restaurant, search: "restaurant"),
    AskCase(ask: "drive-thru chicken sandwich", category: .fastFood, search: "chicken sandwich", mustHaves: [.driveThru]),
    AskCase(ask: "need gas", category: .gas, search: "gas station"),
    AskCase(ask: "cheap gas in the next 20 minutes", category: .gas, search: "gas station"),
    AskCase(ask: "coffee that's open now", category: .coffee, search: "coffee", mustHaves: [.openNow]),
    AskCase(ask: "a quick bite with a drive thru", category: .fastFood, search: "fast food", mustHaves: [.driveThru]),
    AskCase(ask: "fun restaurant for my group of friends", category: .restaurant, search: "restaurant"),
    AskCase(ask: "somewhere healthy for lunch", category: .restaurant, search: "restaurant"),
    AskCase(ask: "iced latte", category: .coffee, search: "coffee"),
    AskCase(ask: "bbq within 15 min", category: .restaurant, search: "bbq", detour: 15),
    AskCase(ask: "kid friendly dinner", category: .restaurant, search: "restaurant"),
    AskCase(ask: "late night tacos still open", category: .restaurant, search: "tacos", mustHaves: [.openNow]),
    AskCase(ask: "fill up the tank", category: .gas, search: "gas station"),
    AskCase(ask: "espresso and a pastry", category: .coffee, search: "coffee"),
    AskCase(ask: "burger and fries no more than 5 minutes off route", category: .fastFood, search: "burger", detour: 5),
    AskCase(ask: "breakfast spot", category: .restaurant, search: "breakfast"),
    AskCase(ask: "sushi place for a date", category: .restaurant, search: "sushi"),
    AskCase(ask: "drive through coffee", category: .coffee, search: "coffee", mustHaves: [.driveThru]),
    AskCase(ask: "best pizza around", category: .restaurant, search: "pizza"),
]

struct AskParserTests {
    @Test(arguments: twentyAsks)
    func rulesReadTheAsk(_ expected: AskCase) {
        let intent = AskService.intent(for: expected.ask, answer: nil, scope: alongRoute)
        #expect(intent.category == expected.category)
        #expect(intent.query == expected.search)
        #expect(intent.mustHaves == expected.mustHaves)
        #expect(maxDetour(intent) == (expected.detour ?? 10))
        #expect(intent.preferences.isEmpty)   // mood words only come from the model
        #expect(intent.request == expected.ask)
    }

    @Test func aDetourLimitOnlyAppliesAlongARoute() {
        let intent = AskService.intent(for: "bbq within 15 min", answer: nil, scope: nearby)
        #expect(maxDetour(intent) == nil)
    }

    @Test func minutesOutsideOneToSixtyAreIgnored() {
        #expect(AskParser.maxDetour(in: "pizza under 0 min") == nil)
        #expect(AskParser.maxDetour(in: "pizza within 90 minutes") == nil)
        #expect(AskParser.maxDetour(in: "a 5-minute detour") == 5)
    }

    @Test(arguments: [("pizza ten minutes away", 10), ("tacos under fifteen min", 15),
                      ("a five-minute detour", 5), ("bbq within twenty five minutes", 25),
                      ("bbq within twenty-five minutes", 25), ("a twenty-five-minute detour", 25),
                      ("Coffee within Sixty minutes", 60)])
    func minutesWrittenAsWordsAreRead(ask: String, minutes: Int) {
        #expect(AskParser.maxDetour(in: ask) == minutes)
    }

    @Test func numberWordsFollowTheSameRules() {
        #expect(AskParser.maxDetour(in: "gas in the next ten minutes") == nil)
        #expect(AskParser.maxDetour(in: "gas in the next twenty-five minutes") == nil)
        #expect(AskParser.maxDetour(in: "pizza within sixty five minutes") == nil)   // over 60
        #expect(AskParser.maxDetour(in: "pizza within seventy minutes") == nil)
        #expect(AskParser.maxDetour(in: "often busy, someone said it's good") == nil)
    }

    // Pasted text can have a non-breaking hyphen instead of "-".
    @Test func typographicHyphensReadLikePlainOnes() {
        #expect(AskParser.maxDetour(in: "a twenty‑five minute detour") == 25)
        #expect(AskParser.maxDetour(in: "a 5‑minute detour") == 5)
    }

    @Test(arguments: [("food within half an hour", 30), ("tacos within a half hour", 30), ("a half-hour detour", 30),
                      ("coffee within half-an-hour", 30), ("coffee in an hour", 60), ("bbq within one hour", 60),
                      ("pizza under 1 hr", 60), ("Coffee in an HOUR", 60)])
    func hoursAreReadAsMinutes(ask: String, minutes: Int) {
        #expect(AskParser.maxDetour(in: ask) == minutes)
    }

    // "Next" is about when, not how far off. An hour and a half is over the 60-minute limit, not 60 or 30.
    @Test(arguments: ["gas in the next 20 minutes", "food in the next half hour", "gas in the next hour",
                      "gas in the next one hour", "bbq within an hour and a half", "bbq within one and a half hours",
                      "pizza within 2 hours", "happy hour drinks"])
    func hoursFollowTheSameRules(ask: String) {
        #expect(AskParser.maxDetour(in: ask) == nil)
    }

    @Test func hoursSetTheDetourLimit() {
        let intent = AskService.intent(for: "Food within half an hour", answer: nil, scope: alongRoute)
        #expect(intent.category == .restaurant)
        #expect(maxDetour(intent) == 30)
    }

    @Test func otherBBQSpellingsSearchForBBQ() {
        for ask in ["barbecue lunch on the way", "barbeque near Asheville", "bar-b-q for dinner"] {
            let intent = AskService.intent(for: ask, answer: nil, scope: alongRoute)
            #expect(intent.category == .restaurant, "\(ask)")
            #expect(intent.query == "bbq", "\(ask)")
        }
    }

    @Test func wordMinutesSetTheDetourLimit() {
        let intent = AskService.intent(for: "bbq within fifteen minutes", answer: nil, scope: alongRoute)
        #expect(maxDetour(intent) == 15)
    }

    @Test(arguments: ["cheap tacos near me", "coffee nearby", "gas around here", "pizza close by",
                      "anything near here?"])
    func nearMeMeansHere(ask: String) {
        #expect(AskParser.wantsNearby(ask))
    }

    @Test(arguments: ["food stop on the way", "bbq near Asheville", "nearly out of gas", "coffee in ten minutes"])
    func otherAsksFollowTheTrip(ask: String) {
        #expect(!AskParser.wantsNearby(ask))
    }

    @Test func avoidTollsIsKept() {
        let intent = AskService.intent(for: "bbq within 15 min", answer: nil,
                                       scope: .alongRoute(maxDetourMinutes: 10, avoidTolls: true))
        guard case .alongRoute(15, true) = intent.scope else {
            Issue.record("expected a 15-minute limit that still avoids tolls")
            return
        }
    }
}

// The same asks through the on-device model. Only runs with Apple Intelligence (the iOS 27.2 simulator
// with Apple Intelligence on in the Mac's System Settings). Must-haves and the detour always come from
// the rules. Fast Food and Restaurant count as each other, since that split is a judgment call; map
// words and mood words can vary, so only their shape is checked. One ask at a time, like the app: 21 at
// once stalled the whole test run for 8 seconds, every ask timed out, and only the rules answered.
// Each ask must get the model's own answer: the rules alone pass the category and detour checks.
@Suite(.serialized, .enabled(if: AskService.isAvailable))
struct AskModelTests {
    // One throwaway ask first, with room for a cold model (it took 8 s in a full run), like the app
    // loading the model when you tap the search field. Every ask after it gets the app's usual 8 seconds.
    private static let warmUp = Task { await AskService(timeout: .seconds(30)).modelAnswer(for: "coffee nearby") }

    private func modelIntent(for ask: String) async -> SearchIntent {
        #expect(await Self.warmUp.value != nil, "the model didn't answer even with 30 seconds")
        let answer = await AskService().modelAnswer(for: ask)
        #expect(answer != nil, "the model didn't answer in 8 seconds, so only the rules were checked")
        return AskService.intent(for: ask, answer: answer, scope: alongRoute)
    }

    @Test(arguments: twentyAsks)
    func modelReadsTheAsk(_ expected: AskCase) async {
        let intent = await modelIntent(for: expected.ask)
        let food: Set<PlaceCategory?> = [.fastFood, .restaurant]
        #expect(intent.category == expected.category || (food.contains(intent.category) && food.contains(expected.category)))
        #expect(intent.mustHaves == expected.mustHaves)
        #expect(maxDetour(intent) == (expected.detour ?? 10))
        #expect((1...3).contains(intent.query.split(separator: " ").count))
        #expect(intent.preferences.count <= 4)
    }

    @Test func moodWordsAreKept() async {
        let intent = await modelIntent(for: "fun restaurant for my group of friends")
        #expect(!intent.preferences.isEmpty)
    }
}

// The cold first ask is tried again; answers the model won't change aren't.
struct AskRetryTests {
    private struct ColdModel: Error {}

    @Test func aFailedFirstTryIsTriedOnceMore() async throws {
        var tries = 0
        let answer = try await AskService.retryingOnce {
            tries += 1
            if tries == 1 { throw ColdModel() }
            return "pizza"
        }
        #expect(answer == "pizza")
        #expect(tries == 2)
    }

    @Test func aSecondFailureGivesUp() async {
        var tries = 0
        await #expect(throws: ColdModel.self) {
            try await AskService.retryingOnce { () async throws -> String in
                tries += 1
                throw ColdModel()
            }
        }
        #expect(tries == 2)
    }

    @available(iOS 26, *)
    @Test func aGuardrailIsNotTriedAgain() async {
        var tries = 0
        await #expect(throws: LanguageModelSession.GenerationError.self) {
            try await AskService.retryingOnce { () async throws -> String in
                tries += 1
                throw LanguageModelSession.GenerationError.guardrailViolation(.init(debugDescription: "test"))
            }
        }
        #expect(tries == 1)
    }

    @Test func aCancelledAskIsNotTriedAgain() {
        #expect(!AskService.isWorthRetrying(CancellationError()))
    }
}

struct AskAnswerTests {
    private func answer(_ category: String = "restaurant", words: String = "pizza", _ preferences: [String] = []) -> AskAnswer {
        AskAnswer(category: category, searchWords: words, preferences: preferences)
    }

    @Test func onlyKnownCategoriesCount() {
        #expect(answer("fastFood").placeCategory == .fastFood)
        #expect(answer("none").placeCategory == nil)
        #expect(answer("pharmacy").placeCategory == nil)
    }

    @Test func searchWordsAreCappedAtThree() {
        #expect(answer(words: "  really good korean bbq ").cleanSearchWords == "really good korean")
        #expect(answer(words: "   ").cleanSearchWords == nil)
    }

    @Test func emptySearchWordsLetTheRulesPick() {
        let intent = AskService.intent(for: "best pizza around", answer: answer(words: " "), scope: alongRoute)
        #expect(intent.query == "pizza")
    }

    @Test func preferencesAreCleanedUp() {
        let messy = answer(words: "restaurant", [" Fun ", "fun", "", String(repeating: "a", count: 51), "Restaurant",
                                                 "drive-thru", "under 10 min", "cozy", "quiet", "loud", "cheap"])
        #expect(messy.cleanPreferences == ["Fun", "cozy", "quiet", "loud"])
    }

    @Test func minutesInWordsAreNotMoods() {
        #expect(answer(words: "restaurant", ["ten minutes", "cozy"]).cleanPreferences == ["cozy"])
        #expect(answer(words: "restaurant", ["within half an hour", "cozy"]).cleanPreferences == ["cozy"])
    }

    @Test func noCategoryFromTheModelFallsBackToTheRules() {
        let intent = AskService.intent(for: "fill up the tank", answer: answer("none", words: "gas"), scope: alongRoute)
        #expect(intent.category == .gas)
        #expect(intent.query == "gas station")
    }

    // Seen in the app: "dinner group" found nothing and "tacos cheap" found pizza.
    @Test(arguments: [("Fun dinner for a group", "restaurant", "dinner group", "restaurant"),
                      ("cheap tacos near me", "fastFood", "tacos cheap", "tacos"),
                      ("Food stop on the way", "restaurant", "food place", "restaurant")])
    func theRulesPickTheMapSearch(ask: String, category: String, modelWords: String, search: String) {
        let intent = AskService.intent(for: ask, answer: answer(category, words: modelWords), scope: alongRoute)
        #expect(intent.query == search)
    }

    @Test func modelWordsSearchWhenThereIsNoCategory() {
        let intent = AskService.intent(for: "somewhere to buy books", answer: answer("none", words: "bookstore"),
                                       scope: nearby)
        #expect(intent.category == nil)
        #expect(intent.query == "bookstore")
    }

    // The model added "cozy" and "good" to asks that didn't say them.
    @Test func moodWordsMustBeInTheAsk() {
        let dinner = AskService.intent(for: "Fun dinner for a group",
                                       answer: answer(words: "dinner", ["fun", "cozy", "good for groups"]),
                                       scope: alongRoute)
        #expect(dinner.preferences == ["fun", "good for groups"])
        let stop = AskService.intent(for: "Food stop on the way", answer: answer(words: "food", ["good"]), scope: alongRoute)
        #expect(stop.preferences.isEmpty)
    }

    @Test func fillerWordsDontGroundAMood() {
        #expect(answer(words: "restaurant", ["good for families"]).preferences(in: "dinner for a group").isEmpty)
        #expect(answer(words: "coffee", ["good"]).preferences(in: "good coffee").isEmpty)
    }

    @Test func mustHavesAndDetourNeverComeFromTheModel() {
        let intent = AskService.intent(for: "fun pizza under 5 min",
                                       answer: answer(words: "pizza", ["fun", "drive-thru", "open now"]),
                                       scope: alongRoute)
        #expect(intent.mustHaves.isEmpty)
        #expect(intent.preferences == ["fun"])
        #expect(maxDetour(intent) == 5)
    }
}

struct SearchIntentSummaryTests {
    @Test func summaryReadsLikeTheAsk() {
        let intent = SearchIntent(query: "restaurant", category: .restaurant, scope: alongRoute,
                                  preferences: ["date night", "vibey"], mustHaves: [.driveThru])
        #expect(intent.summary == "Restaurant · up to 10 min · date night, vibey · Drive-thru")
    }

    @Test func summaryNamesTheDishAndHasNoDetourNearby() {
        let intent = SearchIntent(query: "bbq", category: .restaurant, scope: nearby, preferences: [])
        #expect(intent.summary == "Restaurant · bbq")
    }
}

struct VibeJudgeTests {
    private let funDinner = SearchIntent(query: "restaurant", category: .restaurant, scope: alongRoute,
                                         preferences: ["fun", "good for groups"], request: "Fun dinner for a group")
    private let pig = Recommendation(
        place: Place(id: "pig", name: "Smoky Pig", category: .restaurant,
                     coordinate: CLLocationCoordinate2D(latitude: 35.9, longitude: -79.0)),
        facts: PlaceFacts(foursquareID: "fsq-pig", categories: ["BBQ Joint"],
                          tips: ["Huge tables, great for groups", String(repeating: "x", count: 150),
                                 "Loud on weekends", "fourth tip"]))
    private let barn = Recommendation(
        place: Place(id: "barn", name: "Burger Barn", category: .restaurant,
                     coordinate: CLLocationCoordinate2D(latitude: 35.91, longitude: -79.0)))

    @Test func promptListsEachPlaceByNumberWithItsFacts() {
        let prompt = ModelVibeJudge.prompt(for: funDinner, places: [pig, barn])
        #expect(prompt.contains("Request: Fun dinner for a group"))
        #expect(prompt.contains("Looking for: fun, good for groups"))
        #expect(prompt.contains("1. Smoky Pig"))
        #expect(prompt.contains("Kind: BBQ Joint"))
        #expect(prompt.contains("Tip: \"Huge tables, great for groups\""))
        #expect(!prompt.contains(String(repeating: "x", count: 101)))   // 100 characters per tip
        #expect(!prompt.contains("fourth tip"))                           // 3 tips at most
        #expect(prompt.contains("2. Burger Barn"))
        #expect(prompt.contains("Kind: Restaurant"))                      // ours, when Foursquare has none
    }

    @Test func verdictsMapBackToPlaces() {
        let judgments = ModelVibeJudge.judgments(from: [
            JudgeVerdict(number: 1, fit: "yes", reason: "Huge tables for groups"),
            JudgeVerdict(number: 2, fit: "no", reason: "Burgers to go"),        // no facts to back it up
            JudgeVerdict(number: 3, fit: "yes", reason: "There is no third place"),
            JudgeVerdict(number: 1, fit: "no", reason: "A second answer for 1"),
        ], places: [pig, barn])
        #expect(judgments.count == 2)
        #expect(judgments["pig"] == Judgment(fit: .yes, reason: "Huge tables for groups"))
        #expect(judgments["barn"] == Judgment(fit: .no, reason: nil))
    }

    @Test func badFitWordIsDropped() {
        let judgments = ModelVibeJudge.judgments(from: [JudgeVerdict(number: 1, fit: "sure", reason: "Huge tables")],
                                                 places: [pig])
        #expect(judgments.isEmpty)
    }

    private static let facts = ["BBQ Joint", "Huge tables, great for groups", "Loud on weekends"]

    @Test(arguments: ["", String(repeating: "Huge tables ", count: 7), "Rated 9.1 by locals with huge tables",
                      "Huge tables 5 minutes off the highway", "Huge tables since 1952", "Great place for dinner"])
    func ungroundedReasonsAreRejected(_ reason: String) {
        #expect(!ModelVibeJudge.isGrounded(reason, in: Self.facts))
    }

    @Test(arguments: ["Big table for groups", "Loud BBQ joint"])
    func groundedReasonsPass(_ reason: String) {
        #expect(ModelVibeJudge.isGrounded(reason, in: Self.facts))
    }

    @Test func noModelCallWithoutMoodWords() async {
        let chip = SearchIntent(query: "restaurant", category: .restaurant, scope: alongRoute, preferences: [])
        #expect(!ModelVibeJudge.needsModel(for: chip, places: [pig]))
        #expect(!ModelVibeJudge.needsModel(for: funDinner, places: []))
        #expect(ModelVibeJudge.needsModel(for: funDinner, places: [pig]))
        #expect(await ModelVibeJudge(usesModel: true).judge(chip, places: [pig]).isEmpty)
    }
}

struct FitRankingTests {
    private let funDinner = SearchIntent(query: "restaurant", category: .restaurant, scope: alongRoute,
                                         preferences: ["fun"])

    private func place(_ name: String, _ judgment: Judgment?) -> Recommendation {
        Recommendation(place: Place(id: name, name: name, category: .restaurant,
                                    coordinate: CLLocationCoordinate2D(latitude: 35.9, longitude: -79.0)),
                       routeFit: RouteFit(detourMinutes: 5, milesAhead: 10),
                       facts: PlaceFacts(foursquareID: "fsq-\(name)", isOpenNow: true, categories: ["BBQ Joint"]),
                       judgment: judgment)
    }

    @Test func fitAddsOrTakesPointsButNeverRemoves() {
        let ranked = RankingService().rank([place("Nope", Judgment(fit: .no)), place("None", nil),
                                            place("Maybe", Judgment(fit: .maybe)), place("Fits", Judgment(fit: .yes))],
                                           intent: funDinner, settings: UserSettings(), feedback: [])
        #expect(ranked.map(\.id) == ["Fits", "Maybe", "None", "Nope"])   // Maybe and None tie; ID breaks it
        let score = Dictionary(uniqueKeysWithValues: ranked.map { ($0.id, $0.score) })
        #expect(score["Fits"]! - score["None"]! == RankingService.Points.fitYes)
        #expect(score["Maybe"] == score["None"])
        #expect(score["Nope"]! - score["None"]! == RankingService.Points.fitNo)
    }

    @Test func judgeReasonWinsOnlyWhenItFits() {
        var settings = UserSettings()
        settings.favorites = ["BBQ"]
        let ranked = RankingService().rank([place("A", Judgment(fit: .yes, reason: "Huge tables")),
                                            place("B", Judgment(fit: .no, reason: "Too quiet")),
                                            place("C", Judgment(fit: .maybe, reason: "Hard to say")),
                                            place("D", Judgment(fit: .yes))],
                                           intent: funDinner, settings: settings, feedback: [])
        let reason = Dictionary(uniqueKeysWithValues: ranked.map { ($0.id, $0.reason) })
        #expect(reason["A"] == "Huge tables")
        #expect(reason["B"] == "Matches BBQ")
        #expect(reason["C"] == "Matches BBQ")
        #expect(reason["D"] == "Matches BBQ")
    }
}

@MainActor
struct SearchAskTests {
    let search: SearchViewModel

    init() {
        let folder = FileManager.default.temporaryDirectory.appending(path: "test-\(UUID().uuidString)")
        search = SearchViewModel(settings: SettingsStore(defaults: UserDefaults(suiteName: "test-\(UUID().uuidString)")!),
                                 feedback: FeedbackStore(repository: NoFeedbackBackend(), directory: folder))
        search.asker.usesModel = false
    }

    // No route given, so the search fails right away without a network call; the summary is already set.
    @Test func anAskShowsWhatItUnderstood() async {
        _ = await search.ask("best pizza around", scope: alongRoute, route: nil, from: nil)
        #expect(search.summary == "Restaurant · pizza · up to 10 min")
        #expect(search.title == "best pizza around")
        guard case .failed = search.phase else {
            Issue.record("expected the no-route failure")
            return
        }
    }

    @Test func onlyAsksHaveASummary() async {
        _ = await search.ask("best pizza around", scope: alongRoute, route: nil, from: nil)
        let chip = SearchIntent(query: "restaurant", category: .restaurant, scope: alongRoute, preferences: [])
        _ = await search.run(chip, titled: "Restaurant", ranked: true, route: nil, from: nil)
        #expect(search.summary == nil)
    }

    @Test func clearingRemovesTheSummary() async {
        _ = await search.ask("best pizza around", scope: alongRoute, route: nil, from: nil)
        search.clear()
        #expect(search.summary == nil)
    }
}

//
//  SearchRankingTests.swift
//  RoadTripAppTests
//

import CoreLocation
import Foundation
import Testing
@testable import RoadTripApp

// A server that accepts every change and has no rows, for tests about what the phone shows.
@MainActor
final class NoFeedbackBackend: FeedbackBackend {
    func fetch() async throws -> [PlaceFeedback] { [] }
    func record(_ place: Place, liked: Bool?, visitedAt: Date) async throws {}
    func remove(id: Place.ID) async throws {}
}

private func folder() -> URL {
    FileManager.default.temporaryDirectory.appending(path: "test-\(UUID().uuidString)")
}

private func result(_ name: String, categories: [String] = []) -> Recommendation {
    Recommendation(
        place: Place(id: name, name: name, category: .restaurant,
                     coordinate: CLLocationCoordinate2D(latitude: 35.9, longitude: -79.0)),
        routeFit: RouteFit(detourMinutes: 5, milesAhead: 10),
        facts: PlaceFacts(foursquareID: "fsq-\(name)", isOpenNow: true, categories: categories))
}

// "Food on the way, with a drive-thru": what a chip or an ask would send.
private let foodOnTheWay = SearchIntent(query: "restaurant", category: .restaurant,
                                        scope: .alongRoute(maxDetourMinutes: 10, avoidTolls: false),
                                        preferences: [], mustHaves: [.driveThru])

@MainActor
struct SearchRankingTests {
    let settings = SettingsStore(defaults: UserDefaults(suiteName: "test-\(UUID().uuidString)")!)
    let feedback = FeedbackStore(repository: NoFeedbackBackend(), directory: folder())
    let search: SearchViewModel

    init() {
        search = SearchViewModel(settings: settings, feedback: feedback)
    }

    @Test func anAskIsRankedWithAReasonLine() async {
        settings.settings.favorites = ["BBQ"]
        let found = await search.load(titled: "Food", rankedBy: foodOnTheWay) { _, _ in
            [result("Burger Barn"), result("Smoky Pig", categories: ["BBQ Joint"])]
        }
        #expect(found.map(\.id) == ["Burger Barn", "Smoky Pig"])            // what MapKit gave
        #expect(search.results.map(\.id) == ["Smoky Pig", "Burger Barn"])   // what the screen shows
        #expect(search.results.first?.reason == "Matches BBQ")
        #expect(search.results.last?.reason == nil)                         // so its card shows the address
        #expect(search.mustHaves == [.driveThru])
    }

    @Test func aTypedSearchKeepsMapKitsOrderAndHidesNothing() async {
        settings.settings.avoid = ["Smoky Pig"]
        _ = await search.load(titled: "smoky") { _, _ in [result("Burger Barn"), result("Smoky Pig")] }
        #expect(search.results.map(\.id) == ["Burger Barn", "Smoky Pig"])
        #expect(search.results.allSatisfy { $0.reason == nil })
        #expect(search.mustHaves.isEmpty)
    }

    // Avoid removes Taco Hut; the dislike moves Smoky Pig to the bottom.
    @Test func anAvoidWordOrDislikeChangesTheListRightAway() async {
        _ = await search.load(titled: "Food", rankedBy: foodOnTheWay) { _, _ in
            [result("Smoky Pig"), result("Burger Barn"), result("Taco Hut")]
        }
        feedback.setLiked(false, for: result("Smoky Pig").place)
        settings.settings.avoid = ["taco"]
        #expect(search.results.map(\.id) == ["Burger Barn", "Smoky Pig"])
        #expect(search.found.count == 3)   // Place Detail still finds them, detour and all
    }

    @Test func clearingForgetsTheRanking() async {
        _ = await search.load(titled: "Food", rankedBy: foodOnTheWay) { _, _ in [result("Burger Barn")] }
        search.clear()
        #expect(search.rankedBy == nil)
        #expect(search.mustHaves.isEmpty)
    }

    @Test func mustHavesGoOnlyToPlacesFromTheSearch() async {
        let mapHome = MapHomeViewModel(
            tripSession: TripSession(locationManager: LocationManager(), directory: folder()),
            locationManager: LocationManager(), settings: settings,
            savedPlaces: SavedPlacesStore(directory: folder()), feedback: feedback)
        _ = await mapHome.search.load(titled: "Food", rankedBy: foodOnTheWay) { _, _ in [result("Burger Barn")] }
        #expect(mapHome.mustHaves(for: result("Burger Barn").place) == [.driveThru])
        #expect(mapHome.mustHaves(for: result("A saved place").place).isEmpty)
    }
}

//
//  FeedbackStoreTests.swift
//  RoadTripAppTests
//

import CoreLocation
import Foundation
import Testing
@testable import RoadTripApp

private func place(_ name: String) -> Place {
    Place(id: name, name: name, category: nil, coordinate: CLLocationCoordinate2D(latitude: 35, longitude: -79))
}

// A folder of its own for each test, so tests running at the same time never share files.
private func emptyFolder() -> URL {
    FileManager.default.temporaryDirectory.appending(path: "test-\(UUID().uuidString)")
}

// Stands in for Supabase so these tests run without a network.
@MainActor
private final class FakeFeedbackBackend: FeedbackBackend {
    var rows: [PlaceFeedback] = []
    var offline = false                    // every call fails like a lost signal
    var unreachable: Set<Place.ID> = []    // writes for these places fail like a lost signal
    var refused: Set<Place.ID> = []        // writes for these places are turned down by the "database"
    private(set) var received: [String] = []

    private func check(_ id: Place.ID? = nil) throws {
        if offline { throw URLError(.notConnectedToInternet) }
        if let id, unreachable.contains(id) { throw URLError(.networkConnectionLost) }
        if let id, refused.contains(id) { throw RefusedByDatabase() }
    }

    func fetch() async throws -> [PlaceFeedback] {
        try check()
        return rows
    }

    // Like record_visit: the row ends up exactly as sent.
    func record(_ place: Place, liked: Bool?, visitedAt: Date) async throws {
        try check(place.id)
        received.append("visit \(place.id) \(liked.map { $0 ? "up" : "down" } ?? "none")")
        rows.removeAll { $0.id == place.id }
        rows.append(PlaceFeedback(place: place, liked: liked, visitedAt: visitedAt))
    }

    func remove(id: Place.ID) async throws {
        try check(id)
        received.append("remove \(id)")
        rows.removeAll { $0.id == id }
    }
}

@MainActor
struct FeedbackStoreTests {
    @Test func visitShowsRightAwayAndSurvivesARelaunch() async {
        let folder = emptyFolder()
        let server = FakeFeedbackBackend()
        let store = FeedbackStore(repository: server, directory: folder)
        store.markVisited(place("Sheetz"))
        #expect(store.feedback(for: "Sheetz") != nil)
        await store.load()
        #expect(server.rows.map(\.id) == ["Sheetz"])

        server.offline = true
        let relaunched = FeedbackStore(repository: server, directory: folder)
        #expect(relaunched.feedback(for: "Sheetz") != nil)
        await relaunched.load()
        #expect(relaunched.feedback(for: "Sheetz") != nil)
        #expect(relaunched.errorMessage != nil)
    }

    @Test func offlineChangesSendInOrderOnceBackOnline() async {
        let folder = emptyFolder()
        let server = FakeFeedbackBackend()
        server.offline = true
        let store = FeedbackStore(repository: server, directory: folder)
        store.markVisited(place("Sheetz"))
        store.setLiked(true, for: place("Sheetz"))
        store.remove("Sheetz")
        store.setLiked(false, for: place("Wawa"))
        await store.load()
        #expect(server.received.isEmpty)
        #expect(store.errorMessage != nil)

        // Still waiting after a relaunch, then sent in the order they were made.
        server.offline = false
        let relaunched = FeedbackStore(repository: server, directory: folder)
        await relaunched.load()
        #expect(server.received == ["visit Sheetz none", "visit Sheetz up", "remove Sheetz", "visit Wawa down"])
        #expect(relaunched.visits.map(\.id) == ["Wawa"])
        #expect(relaunched.feedback(for: "Wawa")?.liked == false)
        #expect(relaunched.errorMessage == nil)
    }

    @Test func refusedChangeIsDroppedAndTheServerListShows() async {
        let folder = emptyFolder()
        let server = FakeFeedbackBackend()
        server.rows = [PlaceFeedback(place: place("Sheetz"), liked: true)]
        server.refused = ["Wawa"]
        let store = FeedbackStore(repository: server, directory: folder)
        store.markVisited(place("Wawa"))
        await store.load()
        #expect(store.visits.map(\.id) == ["Sheetz"])
        #expect(store.errorMessage == "Couldn't save your visit to Wawa.")

        // Not sent again on the next launch.
        server.refused = []
        await FeedbackStore(repository: server, directory: folder).load()
        #expect(server.rows.map(\.id) == ["Sheetz"])
    }

    @Test func refreshKeepsWaitingChangesOnTop() async {
        let server = FakeFeedbackBackend()
        server.rows = [PlaceFeedback(place: place("Sheetz"))]
        server.refused = ["Wawa"]
        server.unreachable = ["Sheetz"]
        let store = FeedbackStore(repository: server, directory: emptyFolder())
        store.markVisited(place("Wawa"))            // refused, so the store refreshes from Supabase…
        store.setLiked(true, for: place("Sheetz"))  // …while this is still waiting to send
        await store.load()
        #expect(store.visits.map(\.id) == ["Sheetz"])
        #expect(store.feedback(for: "Sheetz")?.liked == true)
        #expect(server.rows.first?.liked == nil)
    }

    @Test func likingAPlaceNotVisitedYetRecordsTheVisit() async {
        let server = FakeFeedbackBackend()
        let store = FeedbackStore(repository: server, directory: emptyFolder())
        store.setLiked(true, for: place("Sheetz"))
        #expect(store.feedback(for: "Sheetz")?.liked == true)
        await store.load()
        #expect(server.received == ["visit Sheetz up"])
        #expect(server.rows.first?.liked == true)
    }

    // Covers SyncedList.retryIfNeeded, which SavedPlacesStore shares.
    @Test func retryDoesNothingWhenEverythingSynced() async {
        let server = FakeFeedbackBackend()
        let store = FeedbackStore(repository: server, directory: emptyFolder())
        await store.load()
        server.offline = true            // any call now would fail and set an error
        await store.retryIfNeeded()
        #expect(store.errorMessage == nil)
    }

    @Test func retrySendsVisitsMadeOffline() async {
        let server = FakeFeedbackBackend()
        server.offline = true
        let store = FeedbackStore(repository: server, directory: emptyFolder())
        store.setLiked(true, for: place("Sheetz"))
        await store.load()
        #expect(server.received.isEmpty)

        server.offline = false           // signal is back
        await store.retryIfNeeded()
        #expect(server.received == ["visit Sheetz up"])
        #expect(store.errorMessage == nil)
    }

    @Test func tappingTheSameThumbClearsIt() {
        let store = FeedbackStore(repository: FakeFeedbackBackend(), directory: emptyFolder())
        store.toggleLiked(true, for: place("Sheetz"))
        #expect(store.feedback(for: "Sheetz")?.liked == true)
        store.toggleLiked(false, for: place("Sheetz"))
        #expect(store.feedback(for: "Sheetz")?.liked == false)
        store.toggleLiked(false, for: place("Sheetz"))
        #expect(store.feedback(for: "Sheetz")?.liked == nil)
        #expect(store.feedback(for: "Sheetz") != nil)   // still visited
    }

    // Place Detail's flow: Dislike on a new place, then Remove.
    @Test func removingAThumbedVisitSendsBothInOrder() async {
        let server = FakeFeedbackBackend()
        let store = FeedbackStore(repository: server, directory: emptyFolder())
        store.toggleLiked(false, for: place("Sheetz"))
        #expect(store.feedback(for: "Sheetz")?.liked == false)
        store.remove("Sheetz")
        #expect(store.feedback(for: "Sheetz") == nil)

        await store.load()
        #expect(server.received == ["visit Sheetz down", "remove Sheetz"])
        #expect(server.rows.isEmpty)
    }

    @Test func visitingAgainMovesItFirstAndKeepsTheThumbs() async {
        let server = FakeFeedbackBackend()
        server.rows = [
            PlaceFeedback(place: place("Sheetz"), liked: false, visitedAt: .now.addingTimeInterval(-86_400)),
            PlaceFeedback(place: place("Wawa"), visitedAt: .now.addingTimeInterval(-3_600))
        ]
        let store = FeedbackStore(repository: server, directory: emptyFolder())
        await store.load()
        #expect(store.newestFirst.map(\.id) == ["Wawa", "Sheetz"])

        store.markVisited(place("Sheetz"))
        #expect(store.newestFirst.map(\.id) == ["Sheetz", "Wawa"])
        #expect(store.feedback(for: "Sheetz")?.liked == false)

        // Changing the thumbs keeps when it was visited.
        let wawaVisit = store.feedback(for: "Wawa")?.visitedAt
        store.setLiked(true, for: place("Wawa"))
        #expect(store.feedback(for: "Wawa")?.visitedAt == wawaVisit)
    }
}

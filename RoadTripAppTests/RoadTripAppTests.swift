//
//  RoadTripAppTests.swift
//  RoadTripAppTests
//
//  Created by Eric Meyer on 9/30/26.
//

import CoreLocation
import Foundation
import MapKit
import Testing
@testable import RoadTripApp

private func place(_ name: String) -> Place {
    Place(id: name, name: name, category: nil, coordinate: CLLocationCoordinate2D(latitude: 35, longitude: -79))
}

@MainActor
struct SearchLoadingTests {
    private func quickSearch() -> SearchViewModel {
        let search = SearchViewModel()
        search.slowAfter = .milliseconds(30)
        search.timeoutAfter = .milliseconds(120)
        return search
    }

    @Test func finishedSearchShowsItsResults() async {
        let search = quickSearch()
        let found = await search.load(titled: "Gas") { _, _ in Recommendation.samples }
        #expect(found.count == Recommendation.samples.count)
        guard case .loaded = search.phase else { Issue.record("expected loaded"); return }
        #expect(!search.isSlow)
    }

    @Test func partialResultsAppearWhileLoading() async {
        let search = quickSearch()
        var seenDuringLoad = 0
        _ = await search.load(titled: "Gas") { _, onProgress in
            onProgress(SearchProgress(status: "Checking…", found: Array(Recommendation.samples.prefix(2))))
            await MainActor.run { seenDuringLoad = search.results.count }
            return Recommendation.samples
        }
        #expect(seenDuringLoad == 2)
    }

    @Test func slowSearchSaysSoThenTimesOut() async throws {
        let search = quickSearch()
        let load = Task {
            await search.load(titled: "Gas") { _, _ in
                try await Task.sleep(for: .milliseconds(400))
                return Recommendation.samples
            }
        }
        try await Task.sleep(for: .milliseconds(70))
        #expect(search.isSlow)

        try await Task.sleep(for: .milliseconds(120))
        guard case .failed = search.phase else { Issue.record("expected timeout"); return }
        #expect(!search.isSlow)

        // The answer arriving after the timeout must not bring the screen back.
        _ = await load.value
        guard case .failed = search.phase else { Issue.record("late result replaced the timeout"); return }
    }

    @Test func olderSearchCannotOverwriteNewerOne() async throws {
        let search = quickSearch()
        let older = Task {
            await search.load(titled: "Older") { _, _ in
                try await Task.sleep(for: .milliseconds(60))
                return Recommendation.samples
            }
        }
        try await Task.sleep(for: .milliseconds(10))
        _ = await search.load(titled: "Newer") { _, _ in [] }
        _ = await older.value
        #expect(search.title == "Newer")
        #expect(search.results.isEmpty)
    }

    @Test func failedSearchShowsFriendlyMessage() async {
        let search = quickSearch()
        _ = await search.load(titled: "Gas") { _, _ in throw URLError(.notConnectedToInternet) }
        guard case .failed(let message) = search.phase else { Issue.record("expected failure"); return }
        #expect(message.contains("offline"))
    }

    @Test func clearingStopsTheTimeout() async throws {
        let search = quickSearch()
        let load = Task {
            await search.load(titled: "Gas") { _, _ in
                try await Task.sleep(for: .milliseconds(200))
                return []
            }
        }
        try await Task.sleep(for: .milliseconds(10))
        search.clear()
        _ = await load.value
        guard case .idle = search.phase else { Issue.record("expected idle"); return }
    }
}

// A folder of its own for each test, so tests running at the same time never share files.
private func emptyFolder() -> URL {
    FileManager.default.temporaryDirectory.appending(path: "test-\(UUID().uuidString)")
}

private func wilmington() -> MKMapItem {
    let item = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: 34.2, longitude: -77.9)))
    item.name = "Wilmington"
    return item
}

@MainActor
struct TripSessionTests {
    private func session(in folder: URL = emptyFolder()) -> TripSession {
        TripSession(locationManager: LocationManager(), directory: folder)
    }

    @Test func clearingEveryDestinationClearsTheStops() {
        let session = session()
        session.add(wilmington())
        session.toggleStop(place("Sheetz"))
        session.remove(at: IndexSet(integer: 0))
        #expect(session.stops.isEmpty)
    }

    @Test func togglingAStopAddsThenRemovesIt() {
        let session = session()
        session.toggleStop(place("Sheetz"))
        #expect(session.hasStop(place("Sheetz")))
        session.toggleStop(place("Sheetz"))
        #expect(!session.hasStop(place("Sheetz")))
    }

    @Test func oldTripIsOfferedNotLoaded() {
        let folder = emptyFolder()
        let first = session(in: folder)
        first.add(wilmington())
        first.toggleStop(place("Sheetz"))

        let relaunched = session(in: folder)
        #expect(relaunched.waypoints.isEmpty)
        #expect(relaunched.resumableDestinations == ["Wilmington"])

        relaunched.resumeTrip()
        #expect(relaunched.waypoints.map(\.name) == ["Wilmington"])
        #expect(relaunched.hasStop(place("Sheetz")))
        #expect(relaunched.resumableDestinations.isEmpty)
    }

    @Test func dismissedTripIsNotOfferedAgain() {
        let folder = emptyFolder()
        session(in: folder).add(wilmington())
        session(in: folder).dismissResumableTrip()
        #expect(session(in: folder).resumableDestinations.isEmpty)
    }

    @Test func newTripReplacesTheOldOne() {
        let folder = emptyFolder()
        session(in: folder).add(wilmington())

        let relaunched = session(in: folder)
        relaunched.add(MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: 35.8, longitude: -78.6))))
        #expect(relaunched.resumableDestinations.isEmpty)
        #expect(session(in: folder).resumableDestinations.count == 1)
        #expect(session(in: folder).resumableDestinations != ["Wilmington"])
    }

    @Test func clearedTripIsNotOffered() {
        let folder = emptyFolder()
        let first = session(in: folder)
        first.add(wilmington())
        first.remove(at: IndexSet(integer: 0))
        #expect(session(in: folder).resumableDestinations.isEmpty)
    }
}

// Stands in for Supabase so these tests run without a network.
@MainActor
private final class FakeSavedPlacesBackend: SavedPlacesBackend {
    var saved: [SavedPlace] = []
    var offline = false                    // every call fails like a lost signal
    var refused: Set<Place.ID> = []        // changes to these places are turned down by the "database"
    private(set) var received: [String] = []

    private func check(_ id: Place.ID? = nil) throws {
        if offline { throw URLError(.notConnectedToInternet) }
        if let id, refused.contains(id) { throw RefusedByDatabase() }
    }

    func fetch() async throws -> [SavedPlace] {
        try check()
        return saved
    }

    func save(_ place: Place) async throws {
        try check(place.id)
        received.append("save \(place.id)")
        if !saved.contains(where: { $0.id == place.id }) {
            saved.append(SavedPlace(place: place))
        }
    }

    func remove(id: Place.ID) async throws {
        try check(id)
        received.append("remove \(id)")
        saved.removeAll { $0.id == id }
    }

    func setPinned(_ isPinned: Bool, id: Place.ID) async throws {
        try check(id)
        received.append("pin \(id)")
        if let index = saved.firstIndex(where: { $0.id == id }) {
            saved[index].isPinned = isPinned
        }
    }
}

@MainActor
struct SavedPlacesStoreTests {
    @Test func savedPlacesShowBeforeTheNetworkAnswers() async {
        let folder = emptyFolder()
        let server = FakeSavedPlacesBackend()
        server.saved = [SavedPlace(place: place("Sheetz"))]
        await SavedPlacesStore(repository: server, directory: folder).load()

        server.offline = true
        let relaunched = SavedPlacesStore(repository: server, directory: folder)
        #expect(relaunched.contains("Sheetz"))
        await relaunched.load()
        #expect(relaunched.contains("Sheetz"))
        #expect(relaunched.errorMessage != nil)
    }

    @Test func placeSavedOfflineSyncsAfterARelaunch() async {
        let folder = emptyFolder()
        let server = FakeSavedPlacesBackend()
        server.offline = true
        let store = SavedPlacesStore(repository: server, directory: folder)
        store.save(place("Sheetz"))
        await store.load()
        #expect(store.contains("Sheetz"))
        #expect(server.saved.isEmpty)

        server.offline = false
        let relaunched = SavedPlacesStore(repository: server, directory: folder)
        await relaunched.load()
        #expect(server.saved.map(\.id) == ["Sheetz"])
        #expect(relaunched.errorMessage == nil)
    }

    @Test func offlineChangesReachTheServerInOrder() async {
        let server = FakeSavedPlacesBackend()
        server.offline = true
        let store = SavedPlacesStore(repository: server, directory: emptyFolder())
        store.save(place("Sheetz"))
        store.setPinned(true, for: "Sheetz")
        store.remove("Sheetz")
        store.save(place("Wawa"))
        await store.load()

        server.offline = false
        await store.load()
        #expect(server.received == ["save Sheetz", "pin Sheetz", "remove Sheetz", "save Wawa"])
        #expect(store.places.map(\.id) == ["Wawa"])
    }

    @Test func refusedChangeIsDroppedNotRetried() async {
        let folder = emptyFolder()
        let server = FakeSavedPlacesBackend()
        server.refused = ["Sheetz"]
        let store = SavedPlacesStore(repository: server, directory: folder)
        store.save(place("Sheetz"))
        await store.load()
        #expect(!store.contains("Sheetz"))
        #expect(store.errorMessage == "Couldn't save Sheetz.")

        server.refused = []
        await SavedPlacesStore(repository: server, directory: folder).load()
        #expect(server.saved.isEmpty)
    }
}

@MainActor
struct SettingsStoreTests {
    private func emptyDefaults() -> UserDefaults {
        let name = "test-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func notReadyUntilThereAreRealValues() {
        #expect(!SettingsStore(defaults: emptyDefaults()).isReady)
    }

    @Test func savedCopyLoadsOnTheNextLaunch() throws {
        let defaults = emptyDefaults()
        var cached = UserSettings()
        cached.defaultMaxDetourMinutes = 25
        cached.avoidTolls = true
        defaults.set(try JSONEncoder().encode(cached), forKey: "cachedUserSettings")

        let store = SettingsStore(defaults: defaults)
        #expect(store.isReady)
        #expect(store.settings == cached)
    }
}

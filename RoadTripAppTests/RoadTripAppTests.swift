//
//  RoadTripAppTests.swift
//  RoadTripAppTests
//
//  Created by Eric Meyer on 9/30/26.
//

import CoreLocation
import Foundation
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

struct TripTests {
    @Test func summaryShowsFirstAndLastDestination() {
        #expect(Trip(name: "A", destinations: []).summary == "No destinations")
        #expect(Trip(name: "A", destinations: [place("Wilmington")]).summary == "Wilmington")
        #expect(Trip(name: "A", destinations: [place("Raleigh"), place("Durham"), place("Wilmington")]).summary
                == "Raleigh → Wilmington")
    }
}

@MainActor
struct TripSessionTests {
    private func session() -> TripSession {
        TripSession(locationManager: LocationManager())
    }

    @Test func openingASavedTripRestoresItsDestinationsAndStops() {
        let session = session()
        let id = UUID()
        session.load(Trip(id: id, name: "Beach", destinations: [place("Raleigh"), place("Wilmington")],
                          stops: [place("Sheetz")]))
        #expect(session.waypoints.map(\.name) == ["Raleigh", "Wilmington"])
        #expect(session.waypoints.map(\.place.id) == ["Raleigh", "Wilmington"])
        #expect(session.hasStop(place("Sheetz")))
        #expect(session.savedTrip?.id == id)
    }

    @Test func clearingEveryDestinationStartsANewTrip() {
        let session = session()
        session.load(Trip(name: "Beach", destinations: [place("Wilmington")], stops: [place("Sheetz")]))
        session.remove(at: IndexSet(integer: 0))
        #expect(session.stops.isEmpty)
        #expect(session.savedTrip == nil)
    }

    @Test func togglingAStopAddsThenRemovesIt() {
        let session = session()
        session.toggleStop(place("Sheetz"))
        #expect(session.hasStop(place("Sheetz")))
        session.toggleStop(place("Sheetz"))
        #expect(!session.hasStop(place("Sheetz")))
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

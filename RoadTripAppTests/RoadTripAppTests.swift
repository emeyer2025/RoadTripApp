//
//  RoadTripAppTests.swift
//  RoadTripAppTests
//
//  Created by Eric Meyer on 9/30/26.
//

import CoreLocation
import Foundation
import MapKit
import Observation
import Testing
@testable import RoadTripApp

private func place(_ name: String) -> Place {
    Place(id: name, name: name, category: nil, coordinate: CLLocationCoordinate2D(latitude: 35, longitude: -79))
}

// Waits for `condition` instead of sleeping a fixed time. Tests share the main actor,
// so a fixed sleep can come up short when many of them run at once.
@MainActor
private func eventually(within limit: Duration = .seconds(2), _ condition: () -> Bool) async throws -> Bool {
    let deadline = ContinuousClock.now + limit
    while !condition() {
        if ContinuousClock.now >= deadline { return false }
        try await Task.sleep(for: .milliseconds(5))
    }
    return true
}

@MainActor
struct SearchLoadingTests {
    private func quickSearch() -> SearchViewModel {
        let search = SearchViewModel(settings: SettingsStore(defaults: UserDefaults(suiteName: "test-\(UUID().uuidString)")!),
                                     feedback: FeedbackStore(repository: NoFeedbackBackend(), directory: emptyFolder()))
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
        search.timeoutAfter = .milliseconds(300)
        // The answer waits until the test lets it go, so it always comes after the timeout. A fixed
        // one-second answer could beat the timeout when the test run stalled.
        let (answerHeld, letAnswerGo) = AsyncStream<Void>.makeStream()
        defer { letAnswerGo.finish() }
        let load = Task {
            await search.load(titled: "Gas") { _, _ in
                for await _ in answerHeld {}
                return Recommendation.samples
            }
        }
        // Long limits: a busy run can pause this test for seconds, and the wait must not give up
        // in the same pause that delays the screen's change.
        #expect(try await eventually(within: .seconds(10)) { search.isSlow })
        guard case .loading = search.phase else { Issue.record("timed out before saying it was slow"); return }

        #expect(try await eventually(within: .seconds(10)) { if case .failed = search.phase { true } else { false } })
        #expect(!search.isSlow)

        // The answer arriving after the timeout must not bring the screen back.
        letAnswerGo.finish()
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

private func place(_ name: String, latitude: Double, longitude: Double) -> Place {
    Place(id: name, name: name, category: nil, coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude))
}

private let home = place("Home", latitude: 35.9, longitude: -79.0)
private let raleigh = place("Raleigh", latitude: 35.8, longitude: -78.6)
private let sheetz = place("Sheetz", latitude: 35.0, longitude: -78.3)
private let wilmington = place("Wilmington", latitude: 34.2, longitude: -77.9)

// Stands in for MKDirections: counts the legs asked for, and can fail on purpose.
// A route with a real line from start to end, so framing has something to fit. MKRoute() has no line.
private final class LinedRoute: MKRoute {
    private let line: MKPolyline

    init(from: CLLocationCoordinate2D, to: CLLocationCoordinate2D) {
        line = MKPolyline(coordinates: [from, to], count: 2)
        super.init()
    }

    override var polyline: MKPolyline { line }
}

private final class FakeRouter {
    private(set) var legsRouted = 0
    var fails = false

    func route(_ from: CLLocationCoordinate2D, _ to: CLLocationCoordinate2D, _ avoidTolls: Bool) async throws -> MKRoute {
        if fails { throw RouteError.noRouteFound }
        legsRouted += 1
        return MKRoute()
    }
}

@MainActor
struct TripSessionTests {
    private func session(in folder: URL = emptyFolder(),
                         router: FakeRouter = FakeRouter(),
                         location: CLLocationCoordinate2D? = nil) -> TripSession {
        let locationManager = LocationManager()
        locationManager.currentLocation = location
        return TripSession(locationManager: locationManager, directory: folder, routeDelay: .zero,
                           routeLeg: { try await router.route($0, $1, $2) })
    }

    private func names(_ session: TripSession) -> [String] {
        session.items.map(\.name)
    }

    // MARK: Building a trip

    @Test func newTripStartsAtCurrentLocation() {
        let session = session()
        #expect(names(session) == ["Current Location"])
        #expect(!session.hasTrip)
    }

    @Test func addPutsThePlaceAtTheEnd() {
        let session = session()
        session.add(raleigh)
        session.add(wilmington)
        #expect(names(session) == ["Current Location", "Raleigh", "Wilmington"])
    }

    @Test func samePlaceCanBeInTheTripTwice() {
        let session = session()
        session.setStart(.place(home))
        session.add(wilmington)
        session.add(home)
        #expect(names(session) == ["Home", "Wilmington", "Home"])
        #expect(Set(session.items.map(\.id)).count == 3)
    }

    @Test func stopGoesBeforeTheFinalDestination() {
        let session = session()
        session.add(raleigh)
        session.add(wilmington)
        session.insertStop(sheetz)
        #expect(names(session) == ["Current Location", "Raleigh", "Sheetz", "Wilmington"])
    }

    @Test func stopWithNoTripBecomesTheDestination() {
        let session = session()
        session.insertStop(sheetz)
        #expect(names(session) == ["Current Location", "Sheetz"])
    }

    @Test func stopFoundAlongTheRouteGoesInItsLeg() {
        let lengths: [CLLocationDistance] = [10_000, 20_000, 5_000]
        #expect(TripSession.leg(containing: 4_000, legLengths: lengths) == 0)
        #expect(TripSession.leg(containing: 10_000, legLengths: lengths) == 0)
        #expect(TripSession.leg(containing: 12_000, legLengths: lengths) == 1)
        #expect(TripSession.leg(containing: 33_000, legLengths: lengths) == 2)
        #expect(TripSession.leg(containing: 99_000, legLengths: lengths) == 2)
    }

    @Test func newTripReplacesEverything() {
        let session = session()
        session.setStart(.place(home))
        session.add(raleigh)
        session.add(wilmington)
        session.newTrip(to: sheetz)
        #expect(names(session) == ["Current Location", "Sheetz"])
    }

    // Place Detail says "In Your Trip" for these, and Add to Trip skips them.
    @Test func containsAPlaceStartStopAndDestination() {
        let session = session()
        #expect(!session.contains(raleigh.id))

        session.setStart(.place(home))
        session.add(wilmington)
        session.insertStop(raleigh)
        #expect(session.contains(home.id))          // a place start
        #expect(session.contains(raleigh.id))       // a stop
        #expect(session.contains(wilmington.id))    // the destination
        #expect(!session.contains(sheetz.id))

        session.clear()
        #expect(!session.contains(wilmington.id))
    }

    @Test func movingAnItemFirstMakesItTheStart() {
        let session = session()
        session.add(raleigh)
        session.add(wilmington)
        session.move(from: IndexSet(integer: 2), to: 0)
        #expect(names(session) == ["Wilmington", "Current Location", "Raleigh"])
        #expect(!session.startsAtCurrentLocation)
    }

    // MARK: Deleting

    @Test func cannotDeleteBelowTwoItems() {
        let session = session()
        session.add(wilmington)
        session.remove(at: IndexSet(integer: 1))
        session.remove(at: IndexSet(integer: 0))
        #expect(names(session) == ["Current Location", "Wilmington"])
    }

    @Test func cannotDeleteTheOnlyStartingPoint() {
        let session = session()
        session.remove(at: IndexSet(integer: 0))
        #expect(names(session) == ["Current Location"])
    }

    @Test func deletingTheStartMakesTheNextItemTheStart() {
        let session = session()
        session.add(raleigh)
        session.add(wilmington)
        session.remove(at: IndexSet(integer: 0))
        #expect(names(session) == ["Raleigh", "Wilmington"])
    }

    @Test func deletingSeveralAtOnceStillKeepsTwo() {
        let session = session()
        session.add(raleigh)
        session.add(wilmington)
        session.remove(at: IndexSet([1, 2]))
        #expect(session.items.count == 3)
    }

    @Test func clearGoesBackToNoTrip() {
        let session = session()
        session.add(wilmington)
        session.clear()
        #expect(names(session) == ["Current Location"])
    }

    // MARK: Routing

    @Test func routesOneLegPerPairOfItems() async {
        let router = FakeRouter()
        let session = session(router: router)
        session.setStart(.place(home))
        session.add(raleigh)
        session.add(wilmington)
        await session.routeUpdateFinished()
        #expect(router.legsRouted == 2)
        #expect(session.isRouteCurrent)
        #expect(session.legTravelTime(to: 0) == nil)
        #expect(session.legTravelTime(to: 2) != nil)
    }

    @Test func changingOnlyTheStartRoutesAgain() async {
        let router = FakeRouter()
        let session = session(router: router)
        session.setStart(.place(home))
        session.add(wilmington)
        await session.routeUpdateFinished()
        #expect(router.legsRouted == 1)

        session.setStart(.place(raleigh))
        #expect(!session.isRouteCurrent)
        await session.routeUpdateFinished()
        #expect(router.legsRouted == 2)
        #expect(session.isRouteCurrent)
    }

    @Test func switchingTheStartToCurrentLocationRoutesAgain() async {
        let router = FakeRouter()
        let session = session(router: router, location: raleigh.coordinate)
        session.setStart(.place(home))
        session.add(wilmington)
        await session.routeUpdateFinished()

        session.setStart(.currentLocation)
        await session.routeUpdateFinished()
        #expect(router.legsRouted == 2)
        #expect(session.isRouteCurrent)
    }

    @Test func deletingAStopReusesTheLegsThatDidNotChange() async {
        let router = FakeRouter()
        let session = session(router: router)
        session.setStart(.place(home))
        session.add(raleigh)
        session.add(sheetz)
        session.add(wilmington)
        await session.routeUpdateFinished()
        #expect(router.legsRouted == 3)

        // Home → Raleigh is kept; only Raleigh → Wilmington is new.
        session.remove(at: IndexSet(integer: 2))
        await session.routeUpdateFinished()
        #expect(router.legsRouted == 4)
    }

    @Test func tripFromAPlaceRoutesWithoutLocation() async {
        let router = FakeRouter()
        let session = session(router: router, location: nil)
        session.setStart(.place(home))
        session.add(wilmington)
        #expect(!session.needsLocation)
        await session.routeUpdateFinished()
        #expect(session.isRouteCurrent)
    }

    @Test func tripFromCurrentLocationWaitsForLocation() async {
        let router = FakeRouter()
        let session = session(router: router, location: nil)
        session.add(wilmington)
        #expect(session.needsLocation)
        await session.routeUpdateFinished()
        #expect(router.legsRouted == 0)
        #expect(!session.isRouteCurrent)
    }

    // MARK: Start Trip

    @Test func canStartTripFromCurrentLocationOnceRouted() async {
        let session = session(location: raleigh.coordinate)
        #expect(!session.canStartTrip)          // no destination yet
        session.add(wilmington)
        #expect(!session.canStartTrip)          // still routing
        await session.routeUpdateFinished()
        #expect(session.canStartTrip)
    }

    @Test func cannotStartTripFromAChosenPlace() async {
        let session = session(location: raleigh.coordinate)
        session.setStart(.place(home))
        session.add(wilmington)
        await session.routeUpdateFinished()
        #expect(session.isRouteCurrent)          // the route still shows
        #expect(!session.canStartTrip)
    }

    @Test func cannotStartTripWhenRoutingFailed() async {
        let router = FakeRouter()
        router.fails = true
        let session = session(router: router, location: raleigh.coordinate)
        session.add(wilmington)
        await session.routeUpdateFinished()
        #expect(session.routeErrorMessage != nil)
        #expect(!session.canStartTrip)
    }

    // MARK: Kept on the phone

    @Test func oldTripIsOfferedNotLoaded() {
        let folder = emptyFolder()
        let first = session(in: folder)
        first.setStart(.place(home))
        first.add(wilmington)

        let relaunched = session(in: folder)
        #expect(names(relaunched) == ["Current Location"])
        #expect(relaunched.resumableItems.map(\.name) == ["Home", "Wilmington"])

        relaunched.resumeTrip()
        #expect(names(relaunched) == ["Home", "Wilmington"])
        #expect(relaunched.items.map(\.id) == first.items.map(\.id))   // IDs survive the relaunch
        #expect(relaunched.resumableItems.isEmpty)
    }

    @Test func tripSavedInTheOldFormatStillResumes() throws {
        struct OldTrip: Codable {
            var waypoints: [Place]
            var stops: [Place]
        }
        let folder = emptyFolder()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(OldTrip(waypoints: [raleigh, wilmington], stops: [sheetz]))
            .write(to: folder.appending(path: "current-trip.json"))

        let session = session(in: folder)
        #expect(session.resumableItems.map(\.name) == ["Current Location", "Raleigh", "Sheetz", "Wilmington"])
        session.resumeTrip()
        #expect(session.startsAtCurrentLocation)
        #expect(session.items.count == 4)
    }

    @Test func dismissedTripIsNotOfferedAgain() {
        let folder = emptyFolder()
        session(in: folder).add(wilmington)
        session(in: folder).dismissResumableTrip()
        #expect(session(in: folder).resumableItems.isEmpty)
    }

    @Test func newTripReplacesTheOldOne() {
        let folder = emptyFolder()
        session(in: folder).add(wilmington)

        let relaunched = session(in: folder)
        relaunched.add(raleigh)
        #expect(relaunched.resumableItems.isEmpty)
        #expect(session(in: folder).resumableItems.last?.name == "Raleigh")
    }

    @Test func clearedTripIsNotOffered() {
        let folder = emptyFolder()
        let first = session(in: folder)
        first.add(wilmington)
        first.clear()
        #expect(session(in: folder).resumableItems.isEmpty)
    }
}

@MainActor
struct TripPlannerViewModelTests {
    @Test func tripFromAPlaceNeverWaitsForLocation() {
        let session = TripSession(locationManager: LocationManager(), directory: emptyFolder(),
                                  routeLeg: { _, _, _ in MKRoute() })
        session.setStart(.place(home))
        session.add(wilmington)
        let status = TripPlannerViewModel().routeStatus(for: session, hasLocation: false, isLocationDenied: true)
        guard case .calculating = status else { Issue.record("expected calculating, got \(status)"); return }
    }

    @Test func tripFromCurrentLocationAsksForLocation() {
        let session = TripSession(locationManager: LocationManager(), directory: emptyFolder(),
                                  routeLeg: { _, _, _ in MKRoute() })
        session.add(wilmington)
        let status = TripPlannerViewModel().routeStatus(for: session, hasLocation: false, isLocationDenied: true)
        guard case .locationDenied = status else { Issue.record("expected locationDenied, got \(status)"); return }
    }

    // A place opens its details; Current Location as the start changes the start.
    @Test func tappingARowOpensItsPlace() {
        let viewModel = TripPlannerViewModel()
        #expect(viewModel.tap(TripItem(.currentLocation), at: 0) == .changeStart)
        #expect(viewModel.tap(TripItem(.place(home)), at: 0) == .open(home))
        #expect(viewModel.tap(TripItem(.place(raleigh)), at: 2) == .open(raleigh))
        #expect(viewModel.tap(TripItem(.currentLocation), at: 1) == nil)   // moved off the start: nothing to show
    }

    @Test func firstRowIconShowsWhatKindOfStartItIs() {
        let viewModel = TripPlannerViewModel()
        #expect(viewModel.icon(for: TripItem(.currentLocation), at: 0) == "location.fill")
        #expect(viewModel.icon(for: TripItem(.place(home)), at: 0) == "circle")
        #expect(viewModel.icon(for: TripItem(.place(home)), at: 1) == "mappin.circle.fill")
        #expect(viewModel.icon(for: TripItem(.currentLocation), at: 2) == "mappin.circle.fill")
    }

    @Test func startTripHintOnlyForAChosenStart() {
        let session = TripSession(locationManager: LocationManager(), directory: emptyFolder(),
                                  routeLeg: { _, _, _ in MKRoute() })
        let viewModel = TripPlannerViewModel()
        session.add(wilmington)
        #expect(viewModel.startTripHint(for: session) == nil)

        viewModel.picker = .start
        viewModel.chooseStart(.place(home), in: session)
        #expect(viewModel.picker == nil)
        #expect(session.items.first?.name == "Home")
        #expect(viewModel.startTripHint(for: session) != nil)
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

    // The exact JSON the app wrote before SyncedList: the list under "places", plus two unsent changes.
    @Test func fileFromBeforeSyncedListLoadsAndSends() async throws {
        let oldFile = """
            {
              "places": [
                {"isPinned": true, "savedAt": 800000000,
                 "place": {"id": "Sheetz", "name": "Sheetz", "latitude": 35, "longitude": -79}},
                {"isPinned": false, "savedAt": 800000100,
                 "place": {"id": "Wawa", "name": "Wawa", "latitude": 35, "longitude": -79}}
              ],
              "pending": [
                {"save": {"_0": {"isPinned": false, "savedAt": 800000100,
                                 "place": {"id": "Wawa", "name": "Wawa", "latitude": 35, "longitude": -79}}}},
                {"setPinned": {"_0": true, "id": "Sheetz"}}
              ]
            }
            """
        let folder = emptyFolder()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(oldFile.utf8).write(to: folder.appending(path: "saved-places.json"))
        let server = FakeSavedPlacesBackend()
        server.saved = [SavedPlace(place: place("Sheetz"))]

        let store = SavedPlacesStore(repository: server, directory: folder)
        #expect(store.pinnedFirst.map(\.id) == ["Sheetz", "Wawa"])   // shows before the network answers
        await store.load()
        #expect(server.received == ["save Wawa", "pin Sheetz"])
        #expect(server.saved.first?.isPinned == true)
        #expect(store.errorMessage == nil)
    }

    // Views read `places` on the store, which reads the list inside it. SwiftUI tracks reads
    // the way withObservationTracking does, so this is what a view would see.
    @Test func changesReachViewsThroughTheStore() {
        final class Flag: @unchecked Sendable { var changed = false }
        let store = SavedPlacesStore(repository: FakeSavedPlacesBackend(), directory: emptyFolder())
        let flag = Flag()
        withObservationTracking {
            _ = store.places
        } onChange: {
            flag.changed = true
        }
        store.save(place("Sheetz"))
        #expect(flag.changed)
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

    // A copy cached before favorites and avoid existed must still load, or offline settings reset to the defaults.
    @Test func copyFromBeforeFavoritesStillLoads() {
        let defaults = emptyDefaults()
        defaults.set(Data(#"{"default_max_detour_minutes": 25, "avoid_tolls": true}"#.utf8), forKey: "cachedUserSettings")

        let store = SettingsStore(defaults: defaults)
        #expect(store.isReady)
        #expect(store.settings.defaultMaxDetourMinutes == 25)
    }

    // A change made on the phone that hasn't reached the server yet, as after a relaunch.
    private func defaultsWithUnsyncedChange(_ settings: UserSettings) throws -> UserDefaults {
        let defaults = emptyDefaults()
        defaults.set(try JSONEncoder().encode(settings), forKey: "cachedUserSettings")
        defaults.set(true, forKey: "hasUnsyncedSettings")
        return defaults
    }

    @Test func refusedChangeIsDroppedAndTheServerCopyShows() async throws {
        let server = FakeSettingsBackend()
        server.saved = UserSettings(defaultMaxDetourMinutes: 10)
        server.refusesSaves = true
        let defaults = try defaultsWithUnsyncedChange(UserSettings(defaultMaxDetourMinutes: 25, favorites: ["BBQ"]))

        let store = SettingsStore(repository: server, defaults: defaults)
        await store.load()
        #expect(store.settings == server.saved)
        #expect(store.errorMessage == "Couldn't save that change, so your settings were put back.")

        // It isn't sent again on the next launch.
        server.refusesSaves = false
        let relaunched = SettingsStore(repository: server, defaults: defaults)
        #expect(relaunched.settings == server.saved)
        await relaunched.load()
        #expect(server.saves.isEmpty)
    }

    // Dropping refused changes mustn't drop ones that only lacked signal.
    @Test func changeMadeOfflineStillSyncs() async throws {
        let server = FakeSettingsBackend()
        server.offline = true
        let change = UserSettings(defaultMaxDetourMinutes: 25)
        let store = SettingsStore(repository: server, defaults: try defaultsWithUnsyncedChange(change))

        await store.load()
        #expect(store.settings == change)
        #expect(store.errorMessage == "Saved on this phone. It will sync when you're back online.")

        server.offline = false
        await store.load()
        #expect(server.saves == [change])
        #expect(store.errorMessage == nil)
    }

    @Test func retryDoesNothingWhenEverythingSynced() async {
        let server = FakeSettingsBackend()
        let store = SettingsStore(repository: server, defaults: emptyDefaults())
        await store.load()
        await store.retryIfNeeded()
        #expect(server.loads == 1)
        #expect(server.saves.isEmpty)
    }

    @Test func retrySendsAChangeMadeOffline() async throws {
        let server = FakeSettingsBackend()
        server.offline = true
        let change = UserSettings(defaultMaxDetourMinutes: 25)
        let store = SettingsStore(repository: server, defaults: try defaultsWithUnsyncedChange(change))
        await store.load()

        server.offline = false    // signal is back
        await store.retryIfNeeded()
        #expect(server.saves == [change])
        #expect(store.errorMessage == nil)
    }

    @Test func wordListChangesReachTheServer() async {
        let server = FakeSettingsBackend()
        let store = SettingsStore(repository: server, defaults: emptyDefaults())
        await store.load()

        #expect(store.addAvoid("Sushi") == .added)
        #expect(store.addFavorite("sushi") == .moved)
        await store.load()   // sends now instead of after the 600 ms wait
        #expect(server.saved.favorites == ["sushi"] && server.saved.avoid.isEmpty)

        store.remove("Sushi")
        await store.load()
        #expect(server.saved.favorites.isEmpty)
    }

    @Test func nothingChangesBeforeSettingsLoad() {
        let store = SettingsStore(repository: FakeSettingsBackend(), defaults: emptyDefaults())
        #expect(store.addFavorite("BBQ") == .rejected(.notLoaded))
        store.remove("BBQ")
        #expect(store.settings.favorites.isEmpty)
    }
}

// Stands in for Supabase so these tests run without a network.
@MainActor
private final class FakeSettingsBackend: SettingsBackend {
    var saved = UserSettings()
    var offline = false             // every call fails like a lost signal
    var refusesSaves = false        // the "database" turns every save down
    private(set) var saves: [UserSettings] = []
    private(set) var loads = 0

    func load() async throws -> UserSettings {
        loads += 1
        if offline { throw URLError(.notConnectedToInternet) }
        return saved
    }

    func save(_ settings: UserSettings) async throws {
        if offline { throw URLError(.notConnectedToInternet) }
        if refusesSaves { throw RefusedByDatabase() }
        saves.append(settings)
        saved = settings
    }
}

@MainActor
struct MapHomeTripTests {
    private func mapHome(_ session: TripSession,
                         savedPlaces: SavedPlacesStore? = nil,
                         locationManager: LocationManager? = nil) -> MapHomeViewModel {
        let suite = "test-\(UUID().uuidString)"
        return MapHomeViewModel(tripSession: session, locationManager: locationManager ?? LocationManager(),
                                settings: SettingsStore(defaults: UserDefaults(suiteName: suite)!),
                                savedPlaces: savedPlaces ?? SavedPlacesStore(repository: FakeSavedPlacesBackend(),
                                                                             directory: emptyFolder()),
                                feedback: FeedbackStore(repository: NoFeedbackBackend(), directory: emptyFolder()))
    }

    private func session() -> TripSession {
        TripSession(locationManager: LocationManager(), directory: emptyFolder(), routeLeg: { _, _, _ in MKRoute() })
    }

    @Test func directionsReplacesTheTripAndOpensThePlanner() {
        let session = session()
        session.setStart(.place(home))
        session.add(raleigh)
        let model = mapHome(session)
        model.search.preview(Recommendation.samples, titled: "Gas")
        model.path = [.results, .place(wilmington)]

        model.planTrip(to: wilmington)
        #expect(session.items.map(\.name) == ["Current Location", "Wilmington"])
        #expect(model.path == [.tripPlanner])
        #expect(model.detent == .medium)
        #expect(model.search.results.isEmpty)
    }

    @Test func addToTripWithoutARouteGoesBeforeTheFinalDestination() {
        let session = session()
        session.add(raleigh)
        session.add(wilmington)
        let model = mapHome(session)

        model.addToTrip(Recommendation(place: sheetz))
        #expect(session.items.map(\.name) == ["Current Location", "Raleigh", "Sheetz", "Wilmington"])
        #expect(model.path == [.tripPlanner])
    }

    // Opening a trip place from its pin offers Add to Trip; tapping it shouldn't add the place twice.
    @Test func addToTripSkipsAPlaceAlreadyInTheTrip() {
        let session = session()
        session.add(raleigh)
        session.add(wilmington)
        let model = mapHome(session)
        model.path = [.tripPlanner, .place(raleigh)]

        model.addToTrip(Recommendation(place: raleigh))
        #expect(session.items.map(\.name) == ["Current Location", "Raleigh", "Wilmington"])
        #expect(model.path == [.tripPlanner])
    }

    @Test func planButtonRaisesThePeekingSheet() {
        let model = mapHome(session())
        model.openPlanner()
        #expect(model.path == [.tripPlanner])
        #expect(model.detent == .medium)
    }

    // Visited Places lives in the Settings sheet; tapping a place there has to close it to show the place.
    @Test func showingAPlaceClosesSettings() {
        let model = mapHome(session())
        model.openSettings()
        #expect(model.isShowingSettings)
        model.show(place("Sheetz"))
        #expect(!model.isShowingSettings)
        #expect(model.path == [.place(place("Sheetz"))])
    }

    // A trip's pins open their place on top of the planner, so Back returns to it.
    @Test func tappingATripPinOpensItOverThePlanner() {
        let session = session()
        session.setStart(.place(home))
        session.add(raleigh)
        let model = mapHome(session)
        model.openPlanner()

        model.mapSelection = raleigh.id
        #expect(model.path == [.tripPlanner, .place(raleigh)])
        model.mapSelection = home.id   // the start pin too
        #expect(model.path == [.tripPlanner, .place(home)])
    }

    @Test func tappingAPlannerRowOpensItOverThePlanner() {
        let session = session()
        session.setStart(.place(home))
        session.add(raleigh)
        let model = mapHome(session)
        model.openPlanner()

        model.showTripPlace(raleigh)
        #expect(model.path == [.tripPlanner, .place(raleigh)])
    }

    @Test func tripSummaryShowsTimeDistanceAndStops() async {
        let session = TripSession(locationManager: LocationManager(), directory: emptyFolder(), routeDelay: .zero,
                                  routeLeg: { _, _, _ in MKRoute() })
        let model = mapHome(session)
        #expect(model.tripSummary == nil)

        session.setStart(.place(home))
        session.add(wilmington)
        #expect(model.tripSummary == "Finding route…")
        await session.routeUpdateFinished()
        let timeAndDistance = "\(Formatters.travelTime(0)) · \(Formatters.distance(0))"
        #expect(model.tripSummary == timeAndDistance)

        session.insertStop(raleigh)
        session.insertStop(sheetz)
        await session.routeUpdateFinished()
        #expect(model.tripSummary == timeAndDistance + " · 2 stops")
    }

    @Test func goIsOfferedOnlyForATripFromCurrentLocation() async {
        let locationManager = LocationManager()
        locationManager.currentLocation = raleigh.coordinate
        let session = TripSession(locationManager: locationManager, directory: emptyFolder(), routeDelay: .zero,
                                  routeLeg: { _, _, _ in MKRoute() })
        let model = mapHome(session)
        #expect(!model.offersGo)                // no trip

        session.add(wilmington)
        #expect(model.offersGo)                 // shown while routing, but disabled
        #expect(!session.canStartTrip)
        await session.routeUpdateFinished()
        #expect(model.offersGo)
        #expect(session.canStartTrip)           // and now tappable

        session.setStart(.place(home))
        await session.routeUpdateFinished()
        #expect(!model.offersGo)                // a chosen start can't be driven from here
    }

    @Test func endTripClearsTheTrip() {
        let session = session()
        session.setStart(.place(home))
        session.add(raleigh)
        let model = mapHome(session)

        model.endTrip()
        #expect(!session.hasTrip)
        #expect(model.tripSummary == nil)
        #expect(model.cameraPosition.followsUserLocation)
    }

    // A place the app framed (saved, visited, or results) moves the map off the route; Back brings
    // the route into view. The results go through the same frame(_:) as show(_:), but need MapKit.
    @Test func backFromAPlaceTheAppFramedShowsTheRouteAgain() async {
        let model = mapHome(await linedTrip())

        model.path = [.results]
        model.path = []
        #expect(model.cameraPosition.followsUserLocation)   // Back before results: the map never moved

        model.show(raleigh)
        #expect(model.cameraPosition.rect?.contains(MKMapPoint(wilmington.coordinate)) == false)
        model.path = []
        expectRouteFramed(model)
    }

    // A pin you tapped: the map is where you put it, so Back leaves it there.
    @Test func backFromATappedPinLeavesTheMap() async {
        let savedPlaces = SavedPlacesStore(repository: FakeSavedPlacesBackend(), directory: emptyFolder())
        savedPlaces.save(raleigh)
        let model = mapHome(await linedTrip(), savedPlaces: savedPlaces)

        model.mapSelection = raleigh.id
        #expect(model.path == [.place(raleigh)])
        model.path = []
        #expect(model.cameraPosition.followsUserLocation)

        // A pin tapped after the app framed a place: the app moved the map first, so Back still reframes.
        model.show(sheetz)
        model.mapSelection = raleigh.id
        model.path = []
        expectRouteFramed(model)
    }

    // No trip, no route to bring back: Back leaves the map on the place.
    @Test func backWithNoTripLeavesTheMap() {
        let model = mapHome(session())
        model.show(raleigh)
        let shown = model.cameraPosition.rect
        model.path = []
        let numbers = { (rect: MKMapRect?) in rect.map { [$0.minX, $0.minY, $0.width, $0.height] } }
        #expect(shown != nil)
        #expect(numbers(model.cameraPosition.rect) == numbers(shown))
    }

    // Home to Wilmington, with a real line so framing has something to fit.
    private func linedTrip() async -> TripSession {
        let session = TripSession(locationManager: LocationManager(), directory: emptyFolder(), routeDelay: .zero,
                                  routeLeg: { from, to, _ in LinedRoute(from: from, to: to) })
        session.setStart(.place(home))
        session.add(wilmington)
        await session.routeUpdateFinished()
        return session
    }

    private func expectRouteFramed(_ model: MapHomeViewModel) {
        let framed = model.cameraPosition.rect
        #expect(framed?.contains(MKMapPoint(home.coordinate)) == true)
        #expect(framed?.contains(MKMapPoint(wilmington.coordinate)) == true)
    }

    // With location access off there's no "you": the map shows the area around your saved places,
    // wide enough that one place isn't street level. With access on, it follows you as before.
    @Test func homeCameraUsesSavedPlacesWhenLocationIsDenied() {
        let locationManager = LocationManager()
        let savedPlaces = SavedPlacesStore(repository: FakeSavedPlacesBackend(), directory: emptyFolder())
        let model = mapHome(session(), savedPlaces: savedPlaces, locationManager: locationManager)

        locationManager.authorizationStatus = .authorizedWhenInUse
        #expect(model.homeCamera.followsUserLocation)

        locationManager.authorizationStatus = .denied
        #expect(model.homeCamera.rect == nil)       // nothing saved: MapKit's own default

        savedPlaces.save(raleigh)
        let rect = model.homeCamera.rect
        #expect(rect?.contains(MKMapPoint(raleigh.coordinate)) == true)
        let width = (rect?.width ?? 0) / MKMapPointsPerMeterAtLatitude(raleigh.coordinate.latitude)
        #expect(width >= MapHomeViewModel.minHomeWidth)

        model.showHomeIfLocationDenied()
        let numbers = { (rect: MKMapRect?) in rect.map { [$0.minX, $0.minY, $0.width, $0.height] } }
        #expect(numbers(model.cameraPosition.rect) == numbers(rect))
    }

    // One pin per place: a saved place that's in the trip shows only the trip's pin.
    @Test func savedPlacesInTheTripGetNoSecondPin() {
        let store = SavedPlacesStore(repository: FakeSavedPlacesBackend(), directory: emptyFolder())
        store.save(raleigh)
        store.save(sheetz)
        let session = session()
        session.add(raleigh)
        let model = mapHome(session, savedPlaces: store)

        #expect(model.savedPlacesOnMap.map(\.id) == [sheetz.id])
    }
}

// Ask search on Map Home. In this file to reuse MapHomeTripTests' fakes.
extension MapHomeTripTests {
    @Test(arguments: [("Chick-fil-A", false), ("cheap tacos", false), ("fun dinner for a group", true),
                      ("  quiet   coffee shop ", true)])
    func aSentenceReadsLikeAnAsk(text: String, isAsk: Bool) {
        #expect(MapHomeViewModel.readsLikeAsk(text) == isAsk)
    }

    // Waits for the search itself to start, then says whether it ran as an ask: only an ask has a summary.
    private func ranAsAsk(_ model: MapHomeViewModel) async -> Bool? {
        for _ in 0..<10_000 {
            switch model.search.phase {
            case .idle: break
            case .loading(let status, _) where status == "Understanding your ask…": break
            default: return model.search.summary != nil
            }
            await Task.yield()
        }
        return nil
    }

    @Test func returnOnASentenceAsks() async {
        let model = mapHome(session())
        model.canAsk = true
        model.search.asker.usesModel = false   // the rules alone, no model call
        model.search.query = "fill up the tank"    // gas: MapKit only, so no paid Foursquare call
        model.submitQuery()
        #expect(await ranAsAsk(model) == true)
        model.path = []   // back home: cancels the search
    }

    @Test func returnStaysPlainForShortSearchesOrWithoutAI() async {
        let model = mapHome(session())
        model.canAsk = true
        model.search.query = "cheap tacos"
        model.submitQuery()
        #expect(await ranAsAsk(model) == false)
        model.path = []

        model.canAsk = false
        model.search.query = "fun dinner for a group"
        model.submitQuery()
        #expect(await ranAsAsk(model) == false)
        model.path = []
    }

    @Test func suggestionsHideWhileTypingASentence() {
        let model = mapHome(session())
        model.canAsk = true
        model.search.query = "quiet coffee"
        #expect(model.showsSuggestions)
        model.search.query = "quiet coffee shop to work"
        #expect(!model.showsSuggestions)
        model.canAsk = false
        #expect(model.showsSuggestions)
        model.search.query = ""
    }

    @Test func askRowShowsFromTwoWords() {
        let model = mapHome(session())
        model.canAsk = true
        model.search.query = "Starbucks"
        #expect(model.askableQuery == nil)
        model.search.query = " iced latte "
        #expect(model.askableQuery == "iced latte")
        model.canAsk = false
        #expect(model.askableQuery == nil)
    }
}

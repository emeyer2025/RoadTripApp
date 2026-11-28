//
//  SearchPipelineTests.swift
//  RoadTripAppTests
//

import MapKit
import Testing
@testable import RoadTripApp

// A route due north from 35.0 to 36.0 (about 111 km), on the -79.0 meridian.
private let route = RouteGeometry(points: [MKMapPoint(CLLocationCoordinate2D(latitude: 35.0, longitude: -79.0)),
                                           MKMapPoint(CLLocationCoordinate2D(latitude: 36.0, longitude: -79.0))])
private let metersPerDegreeOfLongitude = 91_200.0   // at 35° north

// A place `metersOff` east of the route, `latitude` up it.
private func stop(_ name: String, id: String? = nil, metersOff: Double, latitude: Double = 35.2,
                  facts: PlaceFacts? = nil) -> Recommendation {
    Recommendation(place: Place(id: id ?? name, name: name, category: .restaurant,
                                coordinate: CLLocationCoordinate2D(latitude: latitude,
                                                                   longitude: -79.0 + metersOff / metersPerDegreeOfLongitude)),
                   facts: facts)
}

// 15 restaurants, 200 m to 3 km off the road. "Stop 11" is a BBQ place 2.4 km off: 12th nearest.
private let fifteen = (0..<15).map { i in
    stop(i == 11 ? "Stop 11 BBQ" : "Stop \(i)", metersOff: 200 + Double(i) * 200, latitude: 35.1 + Double(i) * 0.01)
}

private func food(maxDetour: Int = 10, mustHaves: [MustHave] = []) -> SearchIntent {
    SearchIntent(query: "restaurant", category: .restaurant,
                 scope: .alongRoute(maxDetourMinutes: maxDetour, avoidTolls: false),
                 preferences: [], mustHaves: mustHaves)
}

private func inputs(_ settings: UserSettings = UserSettings(), feedback: [PlaceFeedback] = []) -> RankingInputs {
    RankingInputs(settings: settings, feedback: feedback)
}

// Returns the same places for every search circle; the pipeline drops the repeats.
private actor FakeSource: PlaceSource {
    let places: [Recommendation]
    var failing: Int   // how many calls fail before the rest succeed
    var stalling: Int  // how many calls stall for 20 seconds, ignoring cancellation, before the rest answer
    private(set) var calls = 0

    init(_ places: [Recommendation], failing: Int = 0, stalling: Int = 0) {
        self.places = places
        self.failing = failing
        self.stalling = stalling
    }

    func places(matching intent: SearchIntent, near center: CLLocationCoordinate2D,
                radius: CLLocationDistance) async throws -> [Recommendation] {
        calls += 1
        if stalling > 0 {
            stalling -= 1
            await withCheckedContinuation { continuation in
                DispatchQueue.global().asyncAfter(deadline: .now() + 20) { continuation.resume() }
            }
            return []
        }
        if failing > 0 {
            failing -= 1
            throw URLError(.notConnectedToInternet)
        }
        return places
    }

    func places(matching intent: SearchIntent, in region: MKCoordinateRegion) async throws -> [Recommendation] {
        places
    }
}

// Every drive takes 2 minutes each way (a 4-minute detour), and remembers where it went.
private actor FakeDriveTimer: DriveTimer {
    private(set) var destinations: [CLLocationCoordinate2D] = []

    func travelTime(from origin: CLLocationCoordinate2D, to destination: CLLocationCoordinate2D,
                    avoidTolls: Bool) async throws -> TimeInterval {
        destinations.append(destination)
        return 120
    }
}

private struct FakeJudge: VibeJudge {
    let likes: Place.ID
    func willJudge(_ intent: SearchIntent, places: [Recommendation]) -> Bool { true }
    func judge(_ intent: SearchIntent, places: [Recommendation]) async -> [Place.ID: Judgment] {
        places.contains { $0.id == likes } ? [likes: Judgment(fit: .yes, reason: "Big tables")] : [:]
    }
}

@MainActor
struct SearchPipelineTests {
    private func pipeline(_ source: FakeSource, _ timer: FakeDriveTimer = FakeDriveTimer(),
                          judge: any VibeJudge = NoJudge()) -> SearchPipeline {
        var pipeline = SearchPipeline()
        pipeline.source = source
        pipeline.driveTimer = timer
        pipeline.judge = judge
        return pipeline
    }

    private func names(of timer: FakeDriveTimer, in places: [Recommendation]) async -> Set<String> {
        let destinations = await timer.destinations
        return Set(places
            .filter { place in destinations.contains { $0.latitude == place.place.coordinate.latitude
                                                        && $0.longitude == place.place.coordinate.longitude } }
            .map(\.place.name))
    }

    // MARK: Which places get a drive time

    @Test func aRankedSearchReachesPastTheTenNearestForAFavorite() async throws {
        let found = try await pipeline(FakeSource(fifteen))
            .recommendations(for: food(), rankedWith: inputs(UserSettings(favorites: ["BBQ"])), route: route, from: nil)
        #expect(found.contains { $0.place.name == "Stop 11 BBQ" })
        #expect(found.count == SearchPipeline.maxCandidates)
    }

    @Test func aTypedSearchKeepsTheTenNearest() async throws {
        let found = try await pipeline(FakeSource(fifteen))
            .recommendations(for: food(), rankedWith: nil, route: route, from: nil)
        #expect(Set(found.map(\.place.name)) == Set((0..<10).map { "Stop \($0)" }))
    }

    @Test func placesYourRulesRemoveNeverGetADriveTime() async throws {
        let places = [stop("Waffle Spot", metersOff: 300),
                      stop("Taco Hut", metersOff: 400),
                      stop("No Window", metersOff: 500, facts: PlaceFacts(foursquareID: "a", hasDriveThru: false)),
                      stop("Window", metersOff: 600, facts: PlaceFacts(foursquareID: "b", hasDriveThru: true))]
        let timer = FakeDriveTimer()
        let found = try await pipeline(FakeSource(places), timer)
            .recommendations(for: food(mustHaves: [.driveThru]),
                             rankedWith: inputs(UserSettings(avoid: ["taco", "waffle"])),
                             route: route, from: nil)
        #expect(await names(of: timer, in: places) == ["Window"])
        #expect(found.map(\.place.name) == ["Window"])
        #expect(found.first?.facts?.hasDriveThru == true)   // reviews data comes through
    }

    @Test func aGuessedDetourOverYourMaxIsNeverChecked() async throws {
        let timer = FakeDriveTimer()
        _ = try await pipeline(FakeSource(fifteen), timer)
            .recommendations(for: food(maxDetour: 5), rankedWith: inputs(), route: route, from: nil)
        // Up to 1.4 km off guesses 5 minutes or less; 1.6 km and up guess 6 or more.
        #expect(await names(of: timer, in: fifteen) == Set((0..<7).map { "Stop \($0)" }))
    }

    @Test func noMoreThanTenDriveTimesEitherWay() async throws {
        for ranked in [inputs(), nil] {
            let timer = FakeDriveTimer()
            _ = try await pipeline(FakeSource(fifteen), timer)
                .recommendations(for: food(), rankedWith: ranked, route: route, from: nil)
            #expect(await timer.destinations.count == SearchPipeline.maxCandidates)
        }
    }

    @Test func estimatedDetourIsThereAndBackAtThirtyMilesPerHour() {
        #expect(SearchPipeline.estimatedDetour(0) == 0)
        #expect(SearchPipeline.estimatedDetour(200) == 1)     // 520 m of road
        #expect(SearchPipeline.estimatedDetour(1_000) == 4)   // 2.6 km of road: 3.2 min
        #expect(SearchPipeline.estimatedDetour(5_000) == 17)  // the farthest a place can be: 16.2 min
    }

    // MARK: The judge

    @Test func theJudgeReadsRankedFinalistsOnly() async throws {
        let judge = FakeJudge(likes: "Stop 3")
        let ranked = try await pipeline(FakeSource(fifteen), judge: judge)
            .recommendations(for: food(), rankedWith: inputs(), route: route, from: nil)
        #expect(ranked.first { $0.id == "Stop 3" }?.judgment == Judgment(fit: .yes, reason: "Big tables"))
        let typed = try await pipeline(FakeSource(fifteen), judge: judge)
            .recommendations(for: food(), rankedWith: nil, route: route, from: nil)
        #expect(typed.allSatisfy { $0.judgment == nil })
    }

    // Near you, the judge's wait is on the phone: the status says so, and isn't blamed on signal.
    @Test func aNearbyAskSaysWhenTheJudgeReads() async throws {
        let nearby = SearchIntent(query: "restaurant", category: .restaurant,
                                  scope: .near(MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 35.2, longitude: -79.0),
                                                                  latitudinalMeters: 8_000, longitudinalMeters: 8_000)),
                                  preferences: ["fun"])
        var updates: [SearchProgress] = []
        _ = try await pipeline(FakeSource(fifteen), judge: FakeJudge(likes: "Stop 3"))
            .recommendations(for: nearby, rankedWith: inputs(), route: nil, from: nil) { updates.append($0) }
        #expect(updates.count == 1)
        #expect(updates.first?.status == "Checking which places fit your ask…")
        #expect(updates.first?.found.count == fifteen.count)
        #expect(updates.first?.waitsOnNetwork == false)

        // No judge run (a chip, or no Apple Intelligence): no judge step.
        updates = []
        _ = try await pipeline(FakeSource(fifteen))
            .recommendations(for: nearby, rankedWith: inputs(), route: nil, from: nil) { updates.append($0) }
        #expect(updates.isEmpty)
    }

    @Test func theModelJudgeOnlyRunsForMoodWordsWithTheModel() {
        let chip = food()
        let withMood = SearchIntent(query: "restaurant", category: .restaurant, scope: chip.scope, preferences: ["fun"])
        #expect(ModelVibeJudge(usesModel: true).willJudge(withMood, places: fifteen))
        #expect(!ModelVibeJudge(usesModel: true).willJudge(chip, places: fifteen))
        #expect(!ModelVibeJudge(usesModel: false).willJudge(withMood, places: fifteen))
    }

    // MARK: Kept from before

    @Test func repeatsAndPlacesBehindYouAreSkipped() async throws {
        let places = [stop("Behind", metersOff: 300, latitude: 35.05),
                      stop("Ahead", metersOff: 300, latitude: 35.3),
                      stop("Ahead", id: "Ahead again", metersOff: 330, latitude: 35.3)]   // one business, two IDs
        let found = try await pipeline(FakeSource(places))
            .recommendations(for: food(), rankedWith: inputs(), route: route,
                             from: CLLocationCoordinate2D(latitude: 35.1, longitude: -79.0))
        #expect(found.map(\.place.name) == ["Ahead"])
    }

    @Test func oneFailedCircleIsSkippedButAllFailingIsAnError() async throws {
        let some = try await pipeline(FakeSource(fifteen, failing: 1))
            .recommendations(for: food(), rankedWith: inputs(), route: route, from: nil)
        #expect(!some.isEmpty)
        await #expect(throws: URLError.self) {
            _ = try await pipeline(FakeSource(fifteen, failing: 100))
                .recommendations(for: food(), rankedWith: inputs(), route: route, from: nil)
        }
    }

    // A circle stuck on a call that ignores cancellation is skipped at its limit; the others still count.
    @Test func aStalledCircleCantHoldUpTheRest() async throws {
        var stalled = pipeline(FakeSource(fifteen, stalling: 1))
        stalled.circleLimit = .milliseconds(200)
        let start = ContinuousClock.now
        let found = try await stalled.recommendations(for: food(), rankedWith: inputs(), route: route, from: nil)
        #expect(ContinuousClock.now - start < .seconds(10))   // the stall lasts 20
        #expect(!found.isEmpty)
    }

    @Test func partialResultsShowWhileLoading() async throws {
        var updates: [SearchProgress] = []
        _ = try await pipeline(FakeSource(fifteen))
            .recommendations(for: food(), rankedWith: inputs(), route: route, from: nil) { updates.append($0) }
        #expect(updates.first?.found.isEmpty == true)
        #expect(updates.contains { $0.status.hasPrefix("Checking 10 stops") && $0.found.count == 10 })
        #expect(updates.contains { $0.found.contains { $0.isCheckingFit } })
        #expect(updates.allSatisfy { $0.waitsOnNetwork })   // along a route, drive times really are network
    }
}

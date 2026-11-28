//
//  FactsMatcherTests.swift
//  RoadTripAppTests
//

import MapKit
import Testing
@testable import RoadTripApp

// About 0.0009° of latitude is 100 m.
private func mapKit(_ name: String, latitude: Double = 35.9, facts: PlaceFacts? = nil) -> Recommendation {
    Recommendation(place: Place(id: "mk-\(name)-\(latitude)", name: name, category: .restaurant,
                                coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: -79.0)),
                   facts: facts)
}

private func foursquare(_ name: String, id: String? = nil, latitude: Double = 35.9, rating: Double = 8) -> FoursquarePlace {
    FoursquarePlace(name: name, latitude: latitude, longitude: -79.0,
                    facts: PlaceFacts(foursquareID: id ?? "fsq-\(name)", rating: rating))
}

struct FactsMatcherTests {
    @Test(arguments: [("McDonald's", "McDonalds"),
                      ("Starbucks – Franklin St", "Starbucks"),
                      ("Chick-fil-A", "Chick-fil-A Eastgate"),
                      ("Smoky Pig BBQ", "Smoky Pig BBQ")])
    func namesThatMatch(_ a: String, _ b: String) {
        #expect(FactsMatcher.sameName(a, b))
        #expect(FactsMatcher.sameName(b, a))
    }

    @Test(arguments: [("Taco Bell", "Taco Hut"),
                      ("Shell", "Sheetz"),
                      ("Ab", "Ab Diner")])   // too short to match by prefix
    func namesThatDont(_ a: String, _ b: String) {
        #expect(!FactsMatcher.sameName(a, b))
        #expect(!FactsMatcher.sameName(b, a))
    }

    @Test func aNearbyPlaceWithTheSameNameGetsItsFacts() {
        let matched = FactsMatcher.match([mapKit("Smoky Pig BBQ")], with: [foursquare("Smoky Pig BBQ", latitude: 35.9009)])
        #expect(matched.first?.facts?.rating == 8)
    }

    @Test func tooFarAwayMeansNoFacts() {
        let matched = FactsMatcher.match([mapKit("Smoky Pig BBQ")], with: [foursquare("Smoky Pig BBQ", latitude: 35.902)])
        #expect(matched.first?.facts == nil)   // about 220 m
    }

    @Test func twoPossibleMatchesMeansNoFacts() {
        let matched = FactsMatcher.match([mapKit("Starbucks")],
                                         with: [foursquare("Starbucks", id: "a"), foursquare("Starbucks", id: "b", latitude: 35.9005)])
        #expect(matched.first?.facts == nil)
    }

    @Test func aFoursquarePlaceMatchesOnlyOnce() {
        let matched = FactsMatcher.match([mapKit("Waffle Stop"), mapKit("Waffle Stop", latitude: 35.9004)],
                                         with: [foursquare("Waffle Stop")])
        #expect(matched.map { $0.facts != nil } == [true, false])
    }

    @Test func factsAlreadyThereAreKept() {
        let own = PlaceFacts(foursquareID: "own", rating: 6)
        let matched = FactsMatcher.match([mapKit("Smoky Pig BBQ", facts: own)], with: [foursquare("Smoky Pig BBQ")])
        #expect(matched.first?.facts == own)
    }

    @Test func theRegionRadiusReachesTheCorners() {
        let region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 0, longitude: 0),
                                        span: MKCoordinateSpan(latitudeDelta: 0.1, longitudeDelta: 0.1))
        #expect(abs(FactsAddingSource.radius(of: region) - 7_849) < 10)   // half of each side, corner to corner
        let world = MKCoordinateRegion(.world)
        #expect(FactsAddingSource.radius(of: world) == PlaceFactsRepository.maxRadius)
    }
}

// MARK: - FactsAddingSource

private struct FixedSource: PlaceSource {
    let found: [Recommendation]
    var fails = false
    func places(matching intent: SearchIntent, near center: CLLocationCoordinate2D,
                radius: CLLocationDistance) async throws -> [Recommendation] {
        if fails { throw URLError(.notConnectedToInternet) }
        return found
    }
    func places(matching intent: SearchIntent, in region: MKCoordinateRegion) async throws -> [Recommendation] {
        if fails { throw URLError(.notConnectedToInternet) }
        return found
    }
}

private struct FakeFactsBackend: PlaceFactsBackend {
    let places: [FoursquarePlace]
    var fails = false
    func places(matching query: String, near center: CLLocationCoordinate2D,
                radius: CLLocationDistance) async throws -> [FoursquarePlace] {
        if fails { throw URLError(.badServerResponse) }
        return places
    }
}

// Fails its first `failing` calls, then answers. `hangs` never answers until cancelled.
private actor FlakyFactsBackend: PlaceFactsBackend {
    let places: [FoursquarePlace]
    var failing = 0
    var hangs = false
    private(set) var calls = 0

    init(places: [FoursquarePlace], failing: Int = 0, hangs: Bool = false) {
        self.places = places
        self.failing = failing
        self.hangs = hangs
    }

    func places(matching query: String, near center: CLLocationCoordinate2D,
                radius: CLLocationDistance) async throws -> [FoursquarePlace] {
        calls += 1
        if hangs { try await Task.sleep(for: .seconds(3_600)) }
        if failing > 0 {
            failing -= 1
            throw URLError(.badServerResponse)
        }
        return places
    }
}

// Answers after 20 seconds no matter what: it ignores cancellation, like a stuck network wait.
private struct DeafFactsBackend: PlaceFactsBackend {
    func places(matching query: String, near center: CLLocationCoordinate2D,
                radius: CLLocationDistance) async throws -> [FoursquarePlace] {
        await withCheckedContinuation { continuation in
            DispatchQueue.global().asyncAfter(deadline: .now() + 20) { continuation.resume() }
        }
        return []
    }
}

private let coffee = SearchIntent(query: "coffee", category: .coffee,
                                  scope: .alongRoute(maxDetourMinutes: 10, avoidTolls: false), preferences: [])
private let here = CLLocationCoordinate2D(latitude: 35.9, longitude: -79.0)

struct FactsAddingSourceTests {
    @Test func mapKitPlacesGetFoursquaresFacts() async throws {
        let source = FactsAddingSource(base: FixedSource(found: [mapKit("Joe's Coffee"), mapKit("Bean There")]),
                                       facts: FakeFactsBackend(places: [foursquare("Joe's Coffee", rating: 9.2)]))
        let found = try await source.places(matching: coffee, near: here, radius: 8_000)
        #expect(found.map(\.facts?.rating) == [9.2, nil])
    }

    @Test func whenFoursquareFailsTheSearchStillWorks() async throws {
        let source = FactsAddingSource(base: FixedSource(found: [mapKit("Joe's Coffee")]),
                                       facts: FakeFactsBackend(places: [], fails: true))
        let found = try await source.places(matching: coffee, near: here, radius: 8_000)
        #expect(found.count == 1)
        #expect(found.first?.facts == nil)
    }

    @Test func oneFailedFoursquareCallIsTriedAgain() async throws {
        let backend = FlakyFactsBackend(places: [foursquare("Joe's Coffee", rating: 9.2)], failing: 1)
        let source = FactsAddingSource(base: FixedSource(found: [mapKit("Joe's Coffee")]), facts: backend)
        let found = try await source.places(matching: coffee, near: here, radius: 8_000)
        #expect(found.first?.facts?.rating == 9.2)
        #expect(await backend.calls == 2)
    }

    @Test func twoFailedCallsGiveNoFacts() async throws {
        let backend = FlakyFactsBackend(places: [foursquare("Joe's Coffee")], failing: 2)
        let source = FactsAddingSource(base: FixedSource(found: [mapKit("Joe's Coffee")]), facts: backend)
        let found = try await source.places(matching: coffee, near: here, radius: 8_000)
        #expect(found.first?.facts == nil)
        #expect(await backend.calls == 2)   // one retry, not more
    }

    // A Foursquare call that never answers can't hold up MapKit's places.
    @Test func aStalledFoursquareCallIsLeftBehind() async throws {
        let source = FactsAddingSource(base: FixedSource(found: [mapKit("Joe's Coffee")]),
                                       facts: FlakyFactsBackend(places: [foursquare("Joe's Coffee")], hangs: true),
                                       factsLimit: .milliseconds(200))
        let start = ContinuousClock.now
        let found = try await source.places(matching: coffee, in: MKCoordinateRegion(center: here, latitudinalMeters: 8_000,
                                                                                    longitudinalMeters: 8_000))
        // Far under the hour it would wait; loose, since a busy parallel test run delays timers.
        #expect(ContinuousClock.now - start < .seconds(30))
        #expect(found.map(\.place.name) == ["Joe's Coffee"])
        #expect(found.first?.facts == nil)
    }

    // Like a sign-in refresh that hangs: the call ignores cancellation, and the facts still give up on time.
    @Test func aCallThatIgnoresCancellationIsLeftBehind() async throws {
        let source = FactsAddingSource(base: FixedSource(found: [mapKit("Joe's Coffee")]),
                                       facts: DeafFactsBackend(), factsLimit: .milliseconds(200))
        let start = ContinuousClock.now
        let found = try await source.places(matching: coffee, near: here, radius: 8_000)
        #expect(ContinuousClock.now - start < .seconds(10))   // it stalls for 20
        #expect(found.map(\.place.name) == ["Joe's Coffee"])
        #expect(found.first?.facts == nil)
    }

    @Test func whenMapKitFailsTheSearchFails() async {
        let source = FactsAddingSource(base: FixedSource(found: [], fails: true),
                                       facts: FakeFactsBackend(places: [foursquare("Joe's Coffee")]))
        await #expect(throws: URLError.self) {
            _ = try await source.places(matching: coffee, near: here, radius: 8_000)
        }
    }
}

// MARK: - The Edge Function's answer

struct PlaceSearchResponseTests {
    // The shape place-search sends, with made-up values: we can't commit Foursquare's data.
    @Test func decodesTheFunctionsAnswer() throws {
        let json = """
        {"places": [
          {"name": "Smoky Pig BBQ", "latitude": 35.91, "longitude": -79.05,
           "facts": {"foursquare_id": "fsq-1", "rating": 8.7, "is_open_now": true, "has_drive_thru": null,
                     "categories": ["BBQ Joint"], "tips": ["Big tables out back"]}},
          {"name": "Joe's", "latitude": 35.9, "longitude": -79.0,
           "facts": {"foursquare_id": "fsq-2", "rating": null, "is_open_now": null, "has_drive_thru": null,
                     "categories": [], "tips": []}}
        ]}
        """
        let places = try PlaceFactsRepository.decode(Data(json.utf8))
        #expect(places.count == 2)
        #expect(places[0].facts == PlaceFacts(foursquareID: "fsq-1", rating: 8.7, isOpenNow: true,
                                              categories: ["BBQ Joint"], tips: ["Big tables out back"]))
        #expect(places[1].facts.rating == nil)
        #expect(places[1].facts.has(.openNow) == nil)
    }

    @Test func noPlacesIsAnEmptyList() throws {
        #expect(try PlaceFactsRepository.decode(Data(#"{"places": []}"#.utf8)).isEmpty)
    }
}

//
//  SearchPipeline.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/23/26.
//

import MapKit

enum SearchError: LocalizedError {
    case noRoute

    var errorDescription: String? {
        switch self {
        case .noRoute: return "Plan a route to search along it."
        }
    }
}

// A long search's partial results, and what it's doing right now.
struct SearchProgress {
    let status: String
    let found: [Recommendation]
    // False while the on-device AI judge reads: a slow step there isn't a weak signal.
    var waitsOnNetwork = true
}

// Where search candidates come from. MapKit today; Foursquare for food and coffee asks (Task 5),
// which also fills in each place's `facts`.
protocol PlaceSource {
    func places(matching intent: SearchIntent, near center: CLLocationCoordinate2D,
                radius: CLLocationDistance) async throws -> [Recommendation]
    func places(matching intent: SearchIntent, in region: MKCoordinateRegion) async throws -> [Recommendation]
}

// Real drive time between two points. RouteService in the app; a fake in tests.
protocol DriveTimer {
    func travelTime(from origin: CLLocationCoordinate2D, to destination: CLLocationCoordinate2D,
                    avoidTolls: Bool) async throws -> TimeInterval
}

extension RouteService: DriveTimer {}

// Reads each finalist against what the search asked for. Runs while drive times load, so the
// on-device model adds no wait along a route. RankingService turns the fit into points.
protocol VibeJudge {
    // Whether judge(_:places:) will really read them, so the screen can say so first.
    func willJudge(_ intent: SearchIntent, places: [Recommendation]) -> Bool
    func judge(_ intent: SearchIntent, places: [Recommendation]) async -> [Place.ID: Judgment]
}

struct Judgment: Equatable {
    enum Fit { case yes, maybe, no }
    let fit: Fit
    var reason: String? = nil
}

// No judgments: for tests, or a search that shouldn't use the model.
struct NoJudge: VibeJudge {
    func willJudge(_ intent: SearchIntent, places: [Recommendation]) -> Bool { false }
    func judge(_ intent: SearchIntent, places: [Recommendation]) async -> [Place.ID: Judgment] { [:] }
}

// Your settings and visits when the search started, for choosing which places get a drive time.
// The screen still ranks live, so a change made while you look updates the list.
struct RankingInputs {
    let settings: UserSettings
    let feedback: [PlaceFeedback]
}

// Turns a SearchIntent into Recommendations. Chips, the search bar, and AI asks all come through here.
// Along a route, one step at a time: search wide → remove by your rules → score with an estimated
// detour → real drive times for the best 10. A search that isn't ranked (typed text) keeps the 10
// nearest the road instead, like Apple Maps.
struct SearchPipeline {
    // Along-route tuning. MKLocalSearch and MKDirections are both rate-limited,
    // so one search makes at most ~7 place searches and 10 drive-time requests.
    private static let searchSpacing: CLLocationDistance = 16_000        // ~10 mi between search circles
    private static let searchWindow: CLLocationDistance = 96_000         // ~60 mi ahead of you
    private static let searchRadius: CLLocationDistance = 8_000          // ~5 mi around each circle
    private static let maxDistanceFromRoute: CLLocationDistance = 5_000  // straight-line pre-filter
    static let maxCandidates = 10                                        // how many get a real drive time
    // One search circle gets this long; a stalled one is skipped like a failed one, so it can't hold the rest.
    var circleLimit: Duration = .seconds(10)

    var source: any PlaceSource = MapKitPlaceSource()
    var driveTimer: any DriveTimer = RouteService()
    var judge: any VibeJudge = ModelVibeJudge()   // skips itself without Apple Intelligence or mood words
    private let ranking = RankingService()
    private let placeSearch = PlaceSearchService()

    // `inputs` is nil for a search that isn't ranked. `route` and `location` are only used for `.alongRoute`.
    // `onProgress` reports partial results so a long search can show them as they arrive.
    func recommendations(for intent: SearchIntent,
                         rankedWith inputs: RankingInputs? = nil,
                         route: RouteGeometry?,
                         from location: CLLocationCoordinate2D?,
                         onProgress: @escaping @MainActor (SearchProgress) -> Void = { _ in }) async throws -> [Recommendation] {
        switch intent.scope {
        case .near(let region):
            let found = try await source.places(matching: intent, in: region)
            guard let inputs else { return found }
            let best = ranking.rank(found, intent: intent, settings: inputs.settings, feedback: inputs.feedback)
                .prefix(Self.maxCandidates).map(\.recommendation)
            // The judge can take up to 10 seconds. Show what's found while it reads.
            if judge.willJudge(intent, places: best) {
                await onProgress(SearchProgress(status: "Checking which places fit your ask…", found: found,
                                                waitsOnNetwork: false))
            }
            let judgments = await judge.judge(intent, places: best)
            return found.map { judged($0, judgments) }
        case .alongRoute(let maxDetourMinutes, let avoidTolls):
            guard let route, route.length > 0 else { throw SearchError.noRoute }
            return try await alongRoute(intent, inputs: inputs, maxDetourMinutes: maxDetourMinutes,
                                        avoidTolls: avoidTolls, route: route, from: location, onProgress: onProgress)
        }
    }

    // A suggestion can match one place (an address) or many ("Chick-fil-A").
    func recommendations(for suggestion: MKLocalSearchCompletion) async throws -> [Recommendation] {
        try await placeSearch.search(for: suggestion).map { Recommendation(place: Place(mapItem: $0)) }
    }

    // A guess at the detour before MapKit answers: there and back in a straight line, 1.3× for real roads,
    // at 30 mph. Only used to pick finalists; never shown. Straight lines run short, so a place whose guess
    // is already over your max detour would be over for real too.
    static func estimatedDetour(_ metersFromRoute: CLLocationDistance) -> Int {
        Int((metersFromRoute * 2 * 1.3 / 804.672).rounded(.up))   // 804.672 m/min = 30 mph
    }

    // Places ahead of you within `maxDetourMinutes` of the route, nearest first.
    private func alongRoute(_ intent: SearchIntent,
                            inputs: RankingInputs?,
                            maxDetourMinutes: Int,
                            avoidTolls: Bool,
                            route: RouteGeometry,
                            from location: CLLocationCoordinate2D?,
                            onProgress: @escaping @MainActor (SearchProgress) -> Void) async throws -> [Recommendation] {
        let start = location.flatMap { route.projection(of: $0)?.distanceAlong } ?? 0
        let windowMiles = Int((Self.searchWindow / 1_609.344).rounded())
        await onProgress(SearchProgress(status: "Searching the next \(windowMiles) miles…", found: []))

        // 1. Search circles spaced along the next stretch of road. Each one's stops show up as it
        //    finishes. A circle that fails is skipped, but if they all fail the search failed.
        let centers = route.coordinates(every: Self.searchSpacing, from: start, to: start + Self.searchWindow)
        var seen = Set<Place.ID>()
        var nearby: [Nearby] = []
        var firstError: Error?
        var failures = 0
        await withTaskGroup(of: Result<[Recommendation], Error>.self) { group in
            for center in centers {
                group.addTask { [circleLimit] in
                    do {
                        return .success(try await withDeadline(circleLimit) {
                            try await source.places(matching: intent, near: center, radius: Self.searchRadius)
                        })
                    } catch {
                        return .failure(error)
                    }
                }
            }
            for await result in group {
                switch result {
                case .failure(let error):
                    failures += 1
                    firstError = firstError ?? error
                case .success(let found):
                    // Cheap filter by straight-line distance: no repeats, not behind you, close to the road.
                    for recommendation in found {
                        let place = recommendation.place
                        guard seen.insert(place.id).inserted,
                              !nearby.contains(where: { isSameBusiness($0.place, place) }),
                              let spot = route.projection(of: place.coordinate),
                              spot.distanceAlong >= start,
                              spot.distanceFromRoute <= Self.maxDistanceFromRoute
                        else { continue }
                        nearby.append(Nearby(place: place, facts: recommendation.facts, spot: spot))
                    }
                }
                let soFar = finalists(nearby, intent: intent, inputs: inputs, start: start)
                await onProgress(SearchProgress(status: "Searching the next \(windowMiles) miles…",
                                                found: soFar.map(\.checking)))
            }
        }
        try Task.checkCancellation()
        if failures == centers.count, let firstError { throw firstError }

        // 2. Which places get a real drive time: the best 10 for a ranked search, the 10 nearest otherwise.
        let candidates = finalists(nearby, intent: intent, inputs: inputs, start: start)
        let status = "Checking \(candidates.count) stops for detour time…"
        await onProgress(SearchProgress(status: status, found: candidates.map(\.checking)))

        // 3. Real drive time for each finalist, while the judge reads them. Each stop updates as its
        //    answer comes back. Detour ≈ there and back from the closest point on the route.
        async let judging: [Place.ID: Judgment] = inputs == nil ? [:] : judge.judge(intent, places: candidates.map(\.checking))

        var checked: [Place.ID: Recommendation] = [:]
        var tooFar = Set<Place.ID>()
        var firstFitError: Error?
        var fitFailures = 0
        await withTaskGroup(of: (Place.ID, Result<Recommendation?, Error>).self) { group in
            for candidate in candidates {
                group.addTask {
                    do {
                        let seconds = try await driveTimer.travelTime(from: candidate.spot.coordinate,
                                                                      to: candidate.place.coordinate,
                                                                      avoidTolls: avoidTolls)
                        let detourMinutes = Int((seconds * 2 / 60).rounded(.up))
                        guard detourMinutes <= maxDetourMinutes else { return (candidate.place.id, .success(nil)) }
                        let fit = RouteFit(detourMinutes: detourMinutes,
                                           milesAhead: (candidate.spot.distanceAlong - start) / 1_609.344,
                                           distanceAlongRoute: candidate.spot.distanceAlong)
                        return (candidate.place.id, .success(Recommendation(place: candidate.place, routeFit: fit,
                                                                            facts: candidate.facts)))
                    } catch {
                        return (candidate.place.id, .failure(error))
                    }
                }
            }
            for await (id, result) in group {
                switch result {
                case .success(let recommendation?): checked[id] = recommendation
                case .success(nil): tooFar.insert(id)
                case .failure(let error):
                    tooFar.insert(id)
                    fitFailures += 1
                    firstFitError = firstFitError ?? error
                }
                let soFar = candidates
                    .filter { !tooFar.contains($0.place.id) }
                    .sorted { $0.spot.distanceAlong < $1.spot.distanceAlong }
                    .map { checked[$0.place.id] ?? $0.checking }
                await onProgress(SearchProgress(status: status, found: soFar))
            }
        }
        let judgments = await judging
        try Task.checkCancellation()
        if !candidates.isEmpty, fitFailures == candidates.count, let firstFitError { throw firstFitError }

        return checked.values
            .sorted { ($0.routeFit?.milesAhead ?? 0) < ($1.routeFit?.milesAhead ?? 0) }
            .map { judged($0, judgments) }
    }

    // Which places get a real drive time. Ranked: your rules remove places first (Avoid,
    // a missing must-have, closed, a guessed detour over your max), then the best 10 by score with a
    // guessed detour. Not ranked: the 10 nearest the road.
    private func finalists(_ nearby: [Nearby], intent: SearchIntent, inputs: RankingInputs?,
                           start: CLLocationDistance) -> [Nearby] {
        guard let inputs else {
            return Array(nearby.sorted { $0.spot.distanceFromRoute < $1.spot.distanceFromRoute }.prefix(Self.maxCandidates))
        }
        let guessed = nearby.map { near in
            Recommendation(place: near.place,
                           routeFit: RouteFit(detourMinutes: Self.estimatedDetour(near.spot.distanceFromRoute),
                                              milesAhead: (near.spot.distanceAlong - start) / 1_609.344),
                           facts: near.facts)
        }
        let byID = Dictionary(nearby.map { ($0.place.id, $0) }, uniquingKeysWith: { first, _ in first })
        return ranking.rank(guessed, intent: intent, settings: inputs.settings, feedback: inputs.feedback)
            .prefix(Self.maxCandidates)
            .compactMap { byID[$0.id] }
    }

    private func judged(_ recommendation: Recommendation, _ judgments: [Place.ID: Judgment]) -> Recommendation {
        var recommendation = recommendation
        recommendation.judgment = judgments[recommendation.id]
        return recommendation
    }

    private struct Nearby {
        let place: Place
        let facts: PlaceFacts?
        let spot: RouteGeometry.Projection

        // Found, with its drive time still loading.
        var checking: Recommendation {
            Recommendation(place: place, facts: facts, isCheckingFit: true)
        }
    }

    // MapKit sometimes lists one business twice under different IDs.
    private func isSameBusiness(_ a: Place, _ b: Place) -> Bool {
        a.name == b.name && MKMapPoint(a.coordinate).distance(to: MKMapPoint(b.coordinate)) < 100
    }
}

// Today's only source: MapKit's points of interest, with no reviews data.
struct MapKitPlaceSource: PlaceSource {
    private let placeSearch = PlaceSearchService()

    func places(matching intent: SearchIntent, near center: CLLocationCoordinate2D,
                radius: CLLocationDistance) async throws -> [Recommendation] {
        try await placeSearch.findStops(query: intent.query, categories: intent.category?.poiCategories,
                                        near: center, radiusMeters: radius)
            .map { Recommendation(place: Place(mapItem: $0, category: intent.category)) }
    }

    func places(matching intent: SearchIntent, in region: MKCoordinateRegion) async throws -> [Recommendation] {
        try await placeSearch.findDestinations(query: intent.query, categories: intent.category?.poiCategories,
                                               in: region)
            .map { Recommendation(place: Place(mapItem: $0, category: intent.category)) }
    }
}

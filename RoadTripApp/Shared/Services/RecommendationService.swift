//
//  RecommendationService.swift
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
}

// Turns a SearchIntent into Recommendations. Chips, the search bar, and (later) AI search all come through here.
struct RecommendationService {
    // Along-route tuning. MKLocalSearch and MKDirections are both rate-limited,
    // so one search makes at most ~7 place searches and 10 drive-time requests.
    private static let searchSpacing: CLLocationDistance = 16_000        // ~10 mi between search circles
    private static let searchWindow: CLLocationDistance = 96_000         // ~60 mi ahead of you
    private static let searchRadius: CLLocationDistance = 8_000          // ~5 mi around each circle
    private static let maxDistanceFromRoute: CLLocationDistance = 5_000  // straight-line pre-filter
    private static let maxCandidates = 10                                // how many get a real drive time

    private let placeSearch = PlaceSearchService()
    private let routeService = RouteService()

    // `route` and `location` are only used for `.alongRoute`.
    // `onProgress` reports partial results so a long search can show them as they arrive.
    func recommendations(for intent: SearchIntent,
                         route: RouteGeometry?,
                         from location: CLLocationCoordinate2D?,
                         onProgress: @escaping @MainActor (SearchProgress) -> Void = { _ in }) async throws -> [Recommendation] {
        switch intent.scope {
        case .near(let region):
            let items = try await placeSearch.findDestinations(query: intent.query,
                                                               categories: intent.category?.poiCategories,
                                                               in: region)
            return items.map { Recommendation(place: Place(mapItem: $0, category: intent.category)) }
        case .alongRoute(let maxDetourMinutes, let avoidTolls):
            guard let route, route.length > 0 else { throw SearchError.noRoute }
            return try await alongRoute(intent, maxDetourMinutes: maxDetourMinutes, avoidTolls: avoidTolls,
                                        route: route, from: location, onProgress: onProgress)
        }
    }

    // A suggestion can match one place (an address) or many ("Chick-fil-A").
    func recommendations(for suggestion: MKLocalSearchCompletion) async throws -> [Recommendation] {
        try await placeSearch.search(for: suggestion).map { Recommendation(place: Place(mapItem: $0)) }
    }

    // Places ahead of you within `maxDetourMinutes` of the route, nearest first.
    private func alongRoute(_ intent: SearchIntent,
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
        await withTaskGroup(of: Result<[MKMapItem], Error>.self) { group in
            for center in centers {
                group.addTask {
                    do {
                        return .success(try await placeSearch.findStops(query: intent.query,
                                                                        categories: intent.category?.poiCategories,
                                                                        near: center,
                                                                        radiusMeters: Self.searchRadius))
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
                case .success(let items):
                    // 2. Cheap filter by straight-line distance: no repeats, not behind you, close to the road.
                    for item in items {
                        let place = Place(mapItem: item, category: intent.category)
                        guard seen.insert(place.id).inserted,
                              !nearby.contains(where: { isSameBusiness($0.place, place) }),
                              let spot = route.projection(of: place.coordinate),
                              spot.distanceAlong >= start,
                              spot.distanceFromRoute <= Self.maxDistanceFromRoute
                        else { continue }
                        nearby.append(Nearby(place: place, spot: spot))
                    }
                }
                let closest = Self.closest(nearby)
                await onProgress(SearchProgress(status: "Searching the next \(windowMiles) miles…",
                                                found: closest.map { Recommendation(place: $0.place, isCheckingFit: true) }))
            }
        }
        try Task.checkCancellation()
        if failures == centers.count, let firstError { throw firstError }

        // 3. Real drive time for the few that are left. Each stop updates as its answer comes back.
        //    Detour ≈ there and back from the closest point on the route: one request per place.
        let candidates = Self.closest(nearby)
        let status = "Checking \(candidates.count) stops for detour time…"
        await onProgress(SearchProgress(status: status,
                                        found: candidates.map { Recommendation(place: $0.place, isCheckingFit: true) }))

        var checked: [Place.ID: Recommendation] = [:]
        var tooFar = Set<Place.ID>()
        var firstFitError: Error?
        var fitFailures = 0
        await withTaskGroup(of: (Place.ID, Result<Recommendation?, Error>).self) { group in
            for candidate in candidates {
                group.addTask {
                    do {
                        let seconds = try await routeService.travelTime(from: candidate.spot.coordinate,
                                                                        to: candidate.place.coordinate,
                                                                        avoidTolls: avoidTolls)
                        let detourMinutes = Int((seconds * 2 / 60).rounded(.up))
                        guard detourMinutes <= maxDetourMinutes else { return (candidate.place.id, .success(nil)) }
                        let fit = RouteFit(detourMinutes: detourMinutes,
                                           milesAhead: (candidate.spot.distanceAlong - start) / 1_609.344,
                                           distanceAlongRoute: candidate.spot.distanceAlong)
                        return (candidate.place.id, .success(Recommendation(place: candidate.place, routeFit: fit)))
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
                    .map { checked[$0.place.id] ?? Recommendation(place: $0.place, isCheckingFit: true) }
                await onProgress(SearchProgress(status: status, found: soFar))
            }
        }
        try Task.checkCancellation()
        if !candidates.isEmpty, fitFailures == candidates.count, let firstFitError { throw firstFitError }

        return checked.values.sorted { ($0.routeFit?.milesAhead ?? 0) < ($1.routeFit?.milesAhead ?? 0) }
    }

    private struct Nearby {
        let place: Place
        let spot: RouteGeometry.Projection
    }

    private static func closest(_ nearby: [Nearby]) -> [Nearby] {
        Array(nearby.sorted { $0.spot.distanceFromRoute < $1.spot.distanceFromRoute }.prefix(maxCandidates))
    }

    // MapKit sometimes lists one business twice under different IDs.
    private func isSameBusiness(_ a: Place, _ b: Place) -> Bool {
        a.name == b.name && MKMapPoint(a.coordinate).distance(to: MKMapPoint(b.coordinate)) < 100
    }
}

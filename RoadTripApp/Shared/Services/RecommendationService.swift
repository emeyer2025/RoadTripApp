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
    func recommendations(for intent: SearchIntent,
                         route: RouteGeometry?,
                         from location: CLLocationCoordinate2D?) async throws -> [Recommendation] {
        switch intent.scope {
        case .near(let region):
            let items = try await placeSearch.findDestinations(query: intent.query,
                                                               categories: intent.category?.poiCategories,
                                                               in: region)
            return items.map { Recommendation(place: Place(mapItem: $0, category: intent.category)) }
        case .alongRoute(let maxDetourMinutes):
            guard let route, route.length > 0 else { throw SearchError.noRoute }
            return try await alongRoute(intent, maxDetourMinutes: maxDetourMinutes, route: route, from: location)
        }
    }

    // A suggestion can match one place (an address) or many ("Chick-fil-A").
    func recommendations(for suggestion: MKLocalSearchCompletion) async throws -> [Recommendation] {
        try await placeSearch.search(for: suggestion).map { Recommendation(place: Place(mapItem: $0)) }
    }

    // Places ahead of you within `maxDetourMinutes` of the route, nearest first.
    private func alongRoute(_ intent: SearchIntent,
                            maxDetourMinutes: Int,
                            route: RouteGeometry,
                            from location: CLLocationCoordinate2D?) async throws -> [Recommendation] {
        let start = location.flatMap { route.projection(of: $0)?.distanceAlong } ?? 0

        // 1. Search circles spaced along the next stretch of road. A circle that fails is skipped.
        let centers = route.coordinates(every: Self.searchSpacing, from: start, to: start + Self.searchWindow)
        let items: [MKMapItem] = await withTaskGroup(of: [MKMapItem].self) { group in
            for center in centers {
                group.addTask {
                    (try? await placeSearch.findStops(query: intent.query,
                                                      categories: intent.category?.poiCategories,
                                                      near: center,
                                                      radiusMeters: Self.searchRadius)) ?? []
                }
            }
            return await group.reduce(into: []) { $0 += $1 }
        }
        try Task.checkCancellation()

        // 2. Cheap filter by straight-line distance: no repeats, not behind you, close to the road.
        var seen = Set<Place.ID>()
        var nearby: [(place: Place, spot: RouteGeometry.Projection)] = []
        for item in items {
            let place = Place(mapItem: item, category: intent.category)
            guard seen.insert(place.id).inserted,
                  !nearby.contains(where: { isSameBusiness($0.place, place) }),
                  let spot = route.projection(of: place.coordinate),
                  spot.distanceAlong >= start,
                  spot.distanceFromRoute <= Self.maxDistanceFromRoute
            else { continue }
            nearby.append((place, spot))
        }
        let candidates = nearby
            .sorted { $0.spot.distanceFromRoute < $1.spot.distanceFromRoute }
            .prefix(Self.maxCandidates)

        // 3. Real drive time for the few that are left.
        //    Detour ≈ there and back from the closest point on the route: one request per place.
        let found: [Recommendation] = await withTaskGroup(of: Recommendation?.self) { group in
            for (place, spot) in candidates {
                group.addTask {
                    guard let seconds = try? await routeService.travelTime(from: spot.coordinate, to: place.coordinate)
                    else { return nil }
                    let detourMinutes = Int((seconds * 2 / 60).rounded(.up))
                    guard detourMinutes <= maxDetourMinutes else { return nil }
                    let fit = RouteFit(detourMinutes: detourMinutes,
                                       milesAhead: (spot.distanceAlong - start) / 1_609.344)
                    return Recommendation(place: place, routeFit: fit)
                }
            }
            return await group.reduce(into: []) { found, recommendation in
                if let recommendation { found.append(recommendation) }
            }
        }
        try Task.checkCancellation()

        return found.sorted { ($0.routeFit?.milesAhead ?? 0) < ($1.routeFit?.milesAhead ?? 0) }
    }

    // MapKit sometimes lists one business twice under different IDs.
    private func isSameBusiness(_ a: Place, _ b: Place) -> Bool {
        a.name == b.name && MKMapPoint(a.coordinate).distance(to: MKMapPoint(b.coordinate)) < 100
    }
}

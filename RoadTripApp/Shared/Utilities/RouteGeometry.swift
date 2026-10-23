//
//  RouteGeometry.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/23/26.
//

import MapKit

// Positions along a route, worked out from its polyline. Pure math, no network calls.
struct RouteGeometry {
    // Where a coordinate sits relative to the route.
    struct Projection {
        let coordinate: CLLocationCoordinate2D       // the closest point on the route
        let distanceAlong: CLLocationDistance        // meters from the route's start to that point
        let distanceFromRoute: CLLocationDistance    // straight-line meters from the coordinate to that point
    }

    private let points: [MKMapPoint]
    private let distances: [CLLocationDistance]   // meters from the start to each point

    init(points: [MKMapPoint]) {
        self.points = points
        var total: CLLocationDistance = 0
        distances = points.indices.map { i in
            if i > 0 { total += points[i - 1].distance(to: points[i]) }
            return total
        }
    }

    // Joins legs end to end, e.g. `tripSession.legs.map(\.polyline)`.
    init(polylines: [MKPolyline]) {
        self.init(points: polylines.flatMap { Array(UnsafeBufferPointer(start: $0.points(), count: $0.pointCount)) })
    }

    var length: CLLocationDistance {
        distances.last ?? 0
    }

    // The point `distance` meters along the route, clamped to its ends.
    func coordinate(atDistance distance: CLLocationDistance) -> CLLocationCoordinate2D? {
        guard let first = points.first, let last = points.last else { return nil }
        guard distance > 0 else { return first.coordinate }
        guard let i = distances.firstIndex(where: { $0 >= distance }) else { return last.coordinate }

        let a = points[i - 1], b = points[i]
        let segment = distances[i] - distances[i - 1]
        let t = segment > 0 ? (distance - distances[i - 1]) / segment : 0
        return MKMapPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t).coordinate
    }

    // Points every `spacing` meters from `start` to `end` along the route, both ends included.
    func coordinates(every spacing: CLLocationDistance,
                     from start: CLLocationDistance,
                     to end: CLLocationDistance) -> [CLLocationCoordinate2D] {
        let end = min(end, length)
        guard spacing > 0, start <= end else { return [] }
        let marks = Array(stride(from: start, to: end, by: spacing)) + [end]
        return marks.compactMap { coordinate(atDistance: $0) }
    }

    // The closest point on the route to `coordinate`. Nil for an empty route.
    func projection(of coordinate: CLLocationCoordinate2D) -> Projection? {
        guard let first = points.first else { return nil }
        let target = MKMapPoint(coordinate)
        var best = Projection(coordinate: first.coordinate, distanceAlong: 0,
                              distanceFromRoute: target.distance(to: first))

        for i in points.indices.dropFirst() {
            let a = points[i - 1], b = points[i]
            let dx = b.x - a.x, dy = b.y - a.y
            let lengthSquared = dx * dx + dy * dy
            // How far along this segment the closest point is, from 0 (at a) to 1 (at b).
            let t = lengthSquared > 0
                ? max(0, min(1, ((target.x - a.x) * dx + (target.y - a.y) * dy) / lengthSquared))
                : 0
            let closest = MKMapPoint(x: a.x + dx * t, y: a.y + dy * t)
            let away = target.distance(to: closest)
            if away < best.distanceFromRoute {
                best = Projection(coordinate: closest.coordinate,
                                  distanceAlong: distances[i - 1] + a.distance(to: closest),
                                  distanceFromRoute: away)
            }
        }
        return best
    }
}

//
//  RouteGeometryTests.swift
//  RoadTripAppTests
//
//  Created by Eric Meyer on 10/23/26.
//

import MapKit
import Testing
@testable import RoadTripApp

struct RouteGeometryTests {
    // Due north along one meridian: one degree of latitude is about 111 km.
    let south = CLLocationCoordinate2D(latitude: 35.0, longitude: -79.0)
    let north = CLLocationCoordinate2D(latitude: 36.0, longitude: -79.0)
    let oneDegree: CLLocationDistance = 111_000

    var route: RouteGeometry {
        RouteGeometry(points: [MKMapPoint(south), MKMapPoint(north)])
    }

    @Test func lengthMatchesDistance() {
        #expect(abs(route.length - oneDegree) < 1_000)
    }

    @Test func emptyRouteHasNothing() {
        let empty = RouteGeometry(points: [])
        #expect(empty.length == 0)
        #expect(empty.coordinate(atDistance: 100) == nil)
        #expect(empty.projection(of: south) == nil)
        #expect(empty.coordinates(every: 1_000, from: 0, to: 5_000).isEmpty)
    }

    @Test func coordinateHalfwayIsHalfwayUp() throws {
        let middle = try #require(route.coordinate(atDistance: route.length / 2))
        #expect(abs(middle.latitude - 35.5) < 0.01)
        #expect(abs(middle.longitude - -79.0) < 0.0001)
    }

    @Test func coordinateClampsToTheEnds() throws {
        let before = try #require(route.coordinate(atDistance: -500))
        let after = try #require(route.coordinate(atDistance: route.length + 500))
        #expect(abs(before.latitude - 35.0) < 0.0001)
        #expect(abs(after.latitude - 36.0) < 0.0001)
    }

    @Test func coordinatesIncludeBothEnds() {
        #expect(route.coordinates(every: 10_000, from: 0, to: 30_000).count == 4)    // 0, 10, 20, 30 km
        #expect(route.coordinates(every: 10_000, from: 0, to: 25_000).count == 4)    // 0, 10, 20, 25 km
        #expect(route.coordinates(every: 10_000, from: 5_000, to: 5_000).count == 1)
    }

    @Test func coordinatesStopAtTheEndOfTheRoute() throws {
        let marks = route.coordinates(every: 50_000, from: 0, to: 1_000_000)
        #expect(marks.count == 4)   // 0, 50, 100 km, then the end at ~111 km
        let last = try #require(marks.last)
        #expect(abs(last.latitude - 36.0) < 0.0001)
    }

    @Test func projectionOfAPointBesideTheRoute() throws {
        // 0.01° of longitude at 35.5°N is about 906 m.
        let beside = CLLocationCoordinate2D(latitude: 35.5, longitude: -78.99)
        let projection = try #require(route.projection(of: beside))
        #expect(abs(projection.distanceAlong - route.length / 2) < 1_000)
        #expect(abs(projection.distanceFromRoute - 906) < 20)
    }

    @Test func projectionBeforeTheStartClampsToTheStart() throws {
        let behind = CLLocationCoordinate2D(latitude: 34.9, longitude: -79.0)
        let projection = try #require(route.projection(of: behind))
        #expect(projection.distanceAlong == 0)
        #expect(abs(projection.distanceFromRoute - oneDegree / 10) < 500)
    }

    @Test func legsJoinEndToEnd() {
        var firstLeg = [south, CLLocationCoordinate2D(latitude: 35.5, longitude: -79.0)]
        var secondLeg = [CLLocationCoordinate2D(latitude: 35.5, longitude: -79.0), north]
        let joined = RouteGeometry(polylines: [MKPolyline(coordinates: &firstLeg, count: 2),
                                               MKPolyline(coordinates: &secondLeg, count: 2)])
        // MapKit's distance is approximate: the two halves add up ~1.3 m short of the whole.
        #expect(abs(joined.length - route.length) < 10)
    }
}

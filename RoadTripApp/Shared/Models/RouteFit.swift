//
//  RouteFit.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/23/26.
//

// How far off the route a place is. Only exists mid-trip.
struct RouteFit {
    let detourMinutes: Int
    let milesAhead: Double
    // Meters from the route's start to the closest point, so Add to Trip can put it in the right leg.
    var distanceAlongRoute: Double? = nil
}

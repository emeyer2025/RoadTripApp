//
//  Recommendation.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/23/26.
//

import CoreLocation

// One search result: a place, why it was picked, and how it fits the route.
struct Recommendation: Identifiable {
    let place: Place
    var routeFit: RouteFit? = nil   // nil when searching near a point instead of along a route
    var reason: String? = nil       // why it was picked; nil until AI ranking writes one
    var facts: PlaceFacts? = nil    // from the reviews service; nil until it answers or if it has no match
    var isCheckingFit = false       // found, but its drive time is still loading
    var judgment: Judgment? = nil   // how well it fits an ask, from the on-device model (Task 4)

    var id: Place.ID { place.id }
    // Hours only come from the reviews service; MapKit search doesn't give us any.
    var isOpenNow: Bool? { facts?.isOpenNow }
}

// Hard coded recommendations
extension Recommendation {
    // Only its shape is seen, behind a redacted skeleton.
    static let placeholder = Recommendation(
        place: Place(name: "Placeholder gas station", category: .gas,
                     coordinate: CLLocationCoordinate2D(latitude: 0, longitude: 0),
                     address: "123 Placeholder Street, Town"),
        routeFit: RouteFit(detourMinutes: 3, milesAhead: 1.8))

    static let samples: [Recommendation] = [
        Recommendation(
            place: Place(name: "Shell – East Franklin", category: .gas,
                         coordinate: CLLocationCoordinate2D(latitude: 35.9245, longitude: -79.0400)),
            routeFit: RouteFit(detourMinutes: 3, milesAhead: 1.8),
            reason: "Last gas before you hit 15-501",
            facts: PlaceFacts.samples[0]),

        Recommendation(
            place: Place(name: "Time-Out", category: .fastFood,
                         coordinate: CLLocationCoordinate2D(latitude: 35.9128, longitude: -79.0560)),
            routeFit: RouteFit(detourMinutes: 2, milesAhead: 0.6),
            reason: "Chicken biscuit right off Franklin St",
            facts: PlaceFacts.samples[1]),

        Recommendation(
            place: Place(name: "Starbucks – Franklin St", category: .coffee,
                         coordinate: CLLocationCoordinate2D(latitude: 35.9135, longitude: -79.0548)),
            routeFit: RouteFit(detourMinutes: 1, milesAhead: 0.5),
            reason: "Quick coffee on your way out of town",
            facts: PlaceFacts.samples[2]),

        Recommendation(
            place: Place(name: "Chick-fil-A – Eastgate", category: .fastFood,
                         coordinate: CLLocationCoordinate2D(latitude: 35.9330, longitude: -79.0300)),
            routeFit: RouteFit(detourMinutes: 4, milesAhead: 2.5),
            reason: "Fast food you like, under 10 min out of the way",
            facts: PlaceFacts.samples[3])
    ]
}

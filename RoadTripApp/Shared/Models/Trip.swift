//
//  Trip.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/12/26.
//

import Foundation

// A saved road trip. Stored in the `trips`, `trip_waypoints`, and `trip_stops` tables.
struct Trip: Identifiable {
    var id = UUID()
    var name: String
    var destinations: [Place]     // in driving order
    var stops: [Place] = []       // gas, coffee, or food added along the way
    var createdAt: Date = .now

    // "Wilmington" or "Raleigh → Wilmington"
    var summary: String {
        guard let last = destinations.last else { return "No destinations" }
        guard let first = destinations.first, destinations.count > 1 else { return last.name }
        return "\(first.name) → \(last.name)"
    }
}

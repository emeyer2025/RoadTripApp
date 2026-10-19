//
//  Formatters.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/18/26.
//

import Foundation
import CoreLocation

// Shared text formatting so every screen shows times, distances, and prices the same way.
enum Formatters {
    // 5400 → "1 hr, 30 min"
    static func travelTime(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }

    // Uses miles or km based on the user's region.
    static func distance(_ meters: CLLocationDistance) -> String {
        Measurement(value: meters, unit: UnitLength.meters)
            .formatted(.measurement(width: .abbreviated, usage: .road))
    }

    // 2.94 → "$2.94/gal"
    static func gasPrice(_ dollarsPerGallon: Double) -> String {
        String(format: "$%.2f/gal", dollarsPerGallon)
    }
}

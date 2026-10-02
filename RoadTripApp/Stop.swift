//
//  Stop.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 9/30/26.
//

import CoreLocation
import SwiftUICore

struct Stop: Identifiable {
    let id = UUID()

    let name: String
    let category: String
    let coordinate: CLLocationCoordinate2D

    let detourMinutes: Int
    let milesAhead: Double
    let reason: String

    let gasPrice: Double?
    let isOpenNow: Bool?
}

extension Stop {
    var icon: String {
        switch category {
        case "gas": return "fuelpump.fill"
        case "coffee": return "cup.and.saucer.fill"
        case "fast food": return "fork.knife"
        default: return "mappin"
        }
    }

    var color: Color {
        switch category {
        case "gas": return .blue
        case "coffee": return .brown
        case "fast food": return .orange
        default: return .red
        }
    }
}

// Hard coded stops
extension Stop {
    static let samples: [Stop] = [
        Stop(name: "Shell – East Franklin", category: "gas",
             coordinate: CLLocationCoordinate2D(latitude: 35.9245, longitude: -79.0400),
             detourMinutes: 3, milesAhead: 1.8,
             reason: "Cheapest gas before you hit 15-501",
             gasPrice: 2.94, isOpenNow: true),

        Stop(name: "Time-Out", category: "fast food",
             coordinate: CLLocationCoordinate2D(latitude: 35.9128, longitude: -79.0560),
             detourMinutes: 2, milesAhead: 0.6,
             reason: "Chicken biscuit right off Franklin St",
             gasPrice: nil, isOpenNow: true),

        Stop(name: "Starbucks – Franklin St", category: "coffee",
             coordinate: CLLocationCoordinate2D(latitude: 35.9135, longitude: -79.0548),
             detourMinutes: 1, milesAhead: 0.5,
             reason: "Quick coffee on your way out of town",
             gasPrice: nil, isOpenNow: false),

        Stop(name: "Chick-fil-A – Eastgate", category: "fast food",
             coordinate: CLLocationCoordinate2D(latitude: 35.9330, longitude: -79.0300),
             detourMinutes: 4, milesAhead: 2.5,
             reason: "Fast food you like, under 10 min out of the way",
             gasPrice: nil, isOpenNow: true)
    ]
}

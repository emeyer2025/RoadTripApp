//
//  Stop.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 9/30/26.
//

import CoreLocation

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

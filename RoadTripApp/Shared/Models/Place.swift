//
//  Place.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/23/26.
//

import CoreLocation
import SwiftUI

// A business or a plain address. Exists with or without a trip.
struct Place: Identifiable {
    let id = UUID()

    let name: String
    let category: PlaceCategory?   // nil for a plain address
    let coordinate: CLLocationCoordinate2D
    var address: String? = nil

    var icon: String { category?.icon ?? "mappin" }
    var color: Color { category?.color ?? .red }
}

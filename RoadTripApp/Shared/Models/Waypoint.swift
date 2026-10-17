//
//  Waypoint.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/17/26.
//

import MapKit

// One place in the trip's ordered list of destinations.
struct Waypoint: Identifiable {
    let id = UUID()
    let mapItem: MKMapItem

    var name: String { mapItem.name ?? "Unnamed place" }
    var coordinate: CLLocationCoordinate2D { mapItem.placemark.coordinate }
}

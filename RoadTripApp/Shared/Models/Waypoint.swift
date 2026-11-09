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
    let place: Place

    init(mapItem: MKMapItem) {
        self.mapItem = mapItem
        place = Place(mapItem: mapItem)
    }

    // A destination brought back from the phone after the app closed. MapKit's own item
    // can't be stored, so this one is rebuilt from the place's name and coordinate.
    init(place: Place) {
        self.place = place
        mapItem = place.mapItem
    }

    var name: String { place.name }
    var coordinate: CLLocationCoordinate2D { place.coordinate }
}

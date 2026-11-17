//
//  PlaceRecord.swift
//  RoadTripApp
//

import CoreLocation
import Foundation

// One row of `places`, as the database sends and receives it. Shared by the repositories that
// read or write places; the rest of the app only sees Place.
struct PlaceRecord: Codable {
    let id: String
    let name: String
    let category: String?
    let latitude: Double
    let longitude: Double
    let address: String?

    init(_ place: Place) {
        id = place.id
        name = place.name
        category = place.category?.rawValue
        latitude = place.coordinate.latitude
        longitude = place.coordinate.longitude
        address = place.address
    }

    var place: Place {
        Place(id: id,
              name: name,
              category: category.flatMap(PlaceCategory.init(rawValue:)),
              coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
              address: address)
    }
}

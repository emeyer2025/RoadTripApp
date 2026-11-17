//
//  Place.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/23/26.
//

import MapKit
import SwiftUI

// A business or a plain address. Exists with or without a trip.
struct Place: Identifiable {
    var id = UUID().uuidString

    let name: String
    let category: PlaceCategory?   // nil for a plain address
    let coordinate: CLLocationCoordinate2D
    var address: String? = nil
    var phoneNumber: String? = nil   // from MapKit; not stored in the database
    var website: URL? = nil          // from MapKit; not stored in the database

    var icon: String { category?.icon ?? "mappin" }
    var color: Color { category?.color ?? .red }

    var mapItem: MKMapItem {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: coordinate))
        item.name = name
        return item
    }
}

extension Place {
    // MapKit's ID keeps a place the same across searches, so it isn't listed twice.
    // Pass `category` when the search already knows it: a "Fast Food" search returns plain `.restaurant`s.
    init(mapItem: MKMapItem, category: PlaceCategory? = nil) {
        let coordinate = mapItem.placemark.coordinate
        self.init(id: mapItem.identifier?.rawValue ?? "\(coordinate.latitude),\(coordinate.longitude)",
                  name: mapItem.name ?? "Unnamed place",
                  category: category ?? mapItem.pointOfInterestCategory.flatMap(PlaceCategory.init(poi:)),
                  coordinate: coordinate,
                  address: mapItem.placemark.title,
                  phoneNumber: mapItem.phoneNumber,
                  website: mapItem.url)
    }
}

// Two places are the same when MapKit says so, even if a later search has a newer name or address.
extension Place: Hashable {
    static func == (lhs: Place, rhs: Place) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

// So a place can be kept on the phone (saved places, the current trip).
// CLLocationCoordinate2D isn't Codable, so the coordinate is stored as two numbers.
extension Place: Codable {
    private enum CodingKeys: String, CodingKey {
        case id, name, category, latitude, longitude, address, phoneNumber, website
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(id: values.decode(String.self, forKey: .id),
                      name: values.decode(String.self, forKey: .name),
                      // A category this build doesn't know (added by a newer one) reads as none, so the rest still loads.
                      category: values.decodeIfPresent(String.self, forKey: .category).flatMap(PlaceCategory.init(rawValue:)),
                      coordinate: CLLocationCoordinate2D(latitude: values.decode(Double.self, forKey: .latitude),
                                                         longitude: values.decode(Double.self, forKey: .longitude)),
                      address: values.decodeIfPresent(String.self, forKey: .address),
                      phoneNumber: values.decodeIfPresent(String.self, forKey: .phoneNumber),
                      website: values.decodeIfPresent(URL.self, forKey: .website))
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(id, forKey: .id)
        try values.encode(name, forKey: .name)
        try values.encodeIfPresent(category, forKey: .category)
        try values.encode(coordinate.latitude, forKey: .latitude)
        try values.encode(coordinate.longitude, forKey: .longitude)
        try values.encodeIfPresent(address, forKey: .address)
        try values.encodeIfPresent(phoneNumber, forKey: .phoneNumber)
        try values.encodeIfPresent(website, forKey: .website)
    }
}

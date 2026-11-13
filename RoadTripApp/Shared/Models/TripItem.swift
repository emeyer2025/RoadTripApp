//
//  TripItem.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 11/12/26.
//

import Foundation

// One entry in the trip's ordered list. The first is the starting point, the last is the
// final destination, and anything in between is a stop.
struct TripItem: Identifiable, Hashable {
    enum Kind: Hashable {
        case currentLocation   // wherever the phone is when the route is calculated
        case place(Place)
    }

    // The item's own ID, not the place's, so the same place can be in a trip twice
    // (a round trip from home). Saved with the trip so it never changes.
    let id: UUID
    let kind: Kind

    init(_ kind: Kind, id: UUID = UUID()) {
        self.kind = kind
        self.id = id
    }

    var place: Place? {
        if case .place(let place) = kind { place } else { nil }
    }

    var isCurrentLocation: Bool { kind == .currentLocation }

    var name: String { place?.name ?? "Current Location" }
}

// Current Location is stored as an item with no place.
extension TripItem: Codable {
    private enum CodingKeys: String, CodingKey {
        case id, place
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let place = try values.decodeIfPresent(Place.self, forKey: .place)
        self.init(place.map(Kind.place) ?? .currentLocation, id: try values.decode(UUID.self, forKey: .id))
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(id, forKey: .id)
        try values.encodeIfPresent(place, forKey: .place)
    }
}

//
//  SavedPlace.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/30/26.
//

import Foundation

// A place the user saved, like the Library in Apple Maps. One row in `saved_places`.
struct SavedPlace: Identifiable, Codable {
    let place: Place
    var isPinned = false
    var savedAt: Date = .now

    var id: Place.ID { place.id }
}

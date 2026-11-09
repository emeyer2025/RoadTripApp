//
//  SavedPlacesRepository.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/26/26.
//

import CoreLocation
import Foundation
import Supabase

// Reads and writes the signed-in user's saved places.
// Row Level Security on the database makes sure a user only ever gets their own.
struct SavedPlacesRepository {
    private var client: SupabaseClient { SupabaseService.client }

    func fetch() async throws -> [SavedPlace] {
        try await SupabaseService.ensureSignedIn()
        let rows: [SavedPlaceRecord] = try await client.from("saved_places")
            .select("is_pinned, saved_at, places(*)")
            .order("saved_at", ascending: false)
            .execute()
            .value
        return rows.map(\.savedPlace)
    }

    // Adds the place to `places` if it's new and saves it, in one database call.
    func save(_ place: Place) async throws {
        try await SupabaseService.ensureSignedIn()
        try await write(client.rpc("save_place", params: ["place": PlaceRecord(place)]))
    }

    func remove(id: Place.ID) async throws {
        try await SupabaseService.ensureSignedIn()
        try await write(client.from("saved_places").delete().eq("place_id", value: id))
    }

    func setPinned(_ isPinned: Bool, id: Place.ID) async throws {
        try await SupabaseService.ensureSignedIn()
        try await write(client.from("saved_places")
            .update(["is_pinned": isPinned])
            .eq("place_id", value: id))
    }

    // A PostgrestError means the database answered no. Any other error means the request didn't get through.
    private func write(_ request: PostgrestBuilder) async throws {
        do {
            try await request.execute()
        } catch is PostgrestError {
            throw RefusedByDatabase()
        }
    }
}

// Everything SavedPlacesStore needs from the server. SavedPlacesRepository is the real one;
// tests use a fake so they run without a network.
@MainActor
protocol SavedPlacesBackend {
    func fetch() async throws -> [SavedPlace]
    func save(_ place: Place) async throws
    func remove(id: Place.ID) async throws
    func setPinned(_ isPinned: Bool, id: Place.ID) async throws
}

extension SavedPlacesRepository: SavedPlacesBackend {}

// The database turned a change down because it broke one of the schema's rules.
// Unlike a lost connection, sending it again would fail the same way.
struct RefusedByDatabase: Error {}

// MARK: - Database records

// These mirror the tables in supabase/migrations. They stay private to this file;
// the rest of the app only sees SavedPlace and Place.

private struct PlaceRecord: Codable {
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

private struct SavedPlaceRecord: Decodable {
    let isPinned: Bool
    let savedAt: Date
    let places: PlaceRecord

    enum CodingKeys: String, CodingKey {
        case isPinned = "is_pinned"
        case savedAt = "saved_at"
        case places
    }

    var savedPlace: SavedPlace {
        SavedPlace(place: places.place, isPinned: isPinned, savedAt: savedAt)
    }
}

//
//  TripRepository.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/26/26.
//

import CoreLocation
import Foundation
import Supabase

// Reads and writes the signed-in user's saved trips.
// Row Level Security on the database makes sure a user only ever gets their own trips.
struct TripRepository {
    private var client: SupabaseClient { SupabaseService.client }

    func fetchTrips() async throws -> [Trip] {
        try await SupabaseService.ensureSignedIn()
        let rows: [TripRecord] = try await client.from("trips")
            .select("id, name, created_at, trip_waypoints(position, places(*)), trip_stops(places(*))")
            .order("created_at", ascending: false)
            .execute()
            .value
        return rows.map(\.trip)
    }

    // Saves the trip, any new places, and the destination order in one database call.
    @discardableResult
    func saveTrip(name: String, destinations: [Place]) async throws -> Trip.ID {
        try await SupabaseService.ensureSignedIn()
        let params = SaveTripParams(tripName: name, places: destinations.map(PlaceRecord.init))
        return try await client.rpc("save_trip", params: params).execute().value
    }

    func deleteTrip(id: Trip.ID) async throws {
        try await SupabaseService.ensureSignedIn()
        try await client.from("trips").delete().eq("id", value: id).execute()
    }
}

// MARK: - Database records

// These mirror the tables in supabase/migrations. They stay private to this file;
// the rest of the app only sees Trip and Place.

private struct SaveTripParams: Encodable {
    let tripName: String
    let places: [PlaceRecord]

    enum CodingKeys: String, CodingKey {
        case tripName = "trip_name"
        case places
    }
}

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

private struct TripRecord: Decodable {
    let id: UUID
    let name: String
    let createdAt: Date
    let waypoints: [WaypointRecord]
    let stops: [StopRecord]

    enum CodingKeys: String, CodingKey {
        case id, name
        case createdAt = "created_at"
        case waypoints = "trip_waypoints"
        case stops = "trip_stops"
    }

    struct WaypointRecord: Decodable {
        let position: Int
        let places: PlaceRecord
    }

    struct StopRecord: Decodable {
        let places: PlaceRecord
    }

    var trip: Trip {
        Trip(id: id,
             name: name,
             destinations: waypoints.sorted { $0.position < $1.position }.map(\.places.place),
             stops: stops.map(\.places.place),
             createdAt: createdAt)
    }
}

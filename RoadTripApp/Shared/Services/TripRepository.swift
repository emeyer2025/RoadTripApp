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
        saveCache(rows)
        return rows.map(\.trip)
    }

    // The last trips loaded on this phone, for when there's no signal.
    func cachedTrips() -> [Trip] {
        loadCache().map(\.trip)
    }

    // Saves the trip, any new places, and the destination order in one database call,
    // then its stops. If the stops fail, the trip is removed so a retry doesn't leave a copy.
    @discardableResult
    func saveTrip(name: String, destinations: [Place], stops: [Place] = []) async throws -> Trip.ID {
        try await SupabaseService.ensureSignedIn()
        let params = SaveTripParams(tripName: name, places: destinations.map(PlaceRecord.init))
        let id: Trip.ID = try await client.rpc("save_trip", params: params).execute().value
        guard !stops.isEmpty else { return id }
        do {
            try await client.from("places")
                .upsert(stops.map(PlaceRecord.init), onConflict: "id", ignoreDuplicates: true)
                .execute()
            try await client.from("trip_stops")
                .insert(stops.map { NewStopRecord(tripID: id, placeID: $0.id) })
                .execute()
            return id
        } catch {
            try? await deleteTrip(id: id)
            throw error
        }
    }

    func deleteTrip(id: Trip.ID) async throws {
        try await SupabaseService.ensureSignedIn()
        try await client.from("trips").delete().eq("id", value: id).execute()
        saveCache(loadCache().filter { $0.id != id })
    }

    // MARK: - Offline copy

    // One file per user, so a future login can't show someone else's trips.
    private var cacheURL: URL? {
        guard let userID = client.auth.currentUser?.id else { return nil }
        return FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("saved-trips-\(userID.uuidString).json")
    }

    private func saveCache(_ rows: [TripRecord]) {
        guard let cacheURL, let data = try? JSONEncoder().encode(rows) else { return }
        try? data.write(to: cacheURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    private func loadCache() -> [TripRecord] {
        guard let cacheURL, let data = try? Data(contentsOf: cacheURL) else { return [] }
        return (try? JSONDecoder().decode([TripRecord].self, from: data)) ?? []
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

private struct NewStopRecord: Encodable {
    let tripID: UUID
    let placeID: String

    enum CodingKeys: String, CodingKey {
        case tripID = "trip_id"
        case placeID = "place_id"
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

private struct TripRecord: Codable {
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

    struct WaypointRecord: Codable {
        let position: Int
        let places: PlaceRecord
    }

    struct StopRecord: Codable {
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

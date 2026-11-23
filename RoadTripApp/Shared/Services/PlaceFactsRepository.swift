//
//  PlaceFactsRepository.swift
//  RoadTripApp
//

import CoreLocation
import Foundation
import Supabase

// One Foursquare place from the place-search Edge Function: where it is, so it can be matched to a
// MapKit place, and its facts. Decodable only, like PlaceFacts: Foursquare's terms say we can't store it.
struct FoursquarePlace: Decodable, Equatable, Sendable {
    let name: String
    let latitude: Double
    let longitude: Double
    let facts: PlaceFacts

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

// Everything FactsAddingSource needs from the server. PlaceFactsRepository is the real one;
// tests use a fake so they run without a network. Sendable so a call can run under a time limit.
protocol PlaceFactsBackend: Sendable {
    func places(matching query: String, near center: CLLocationCoordinate2D,
                radius: CLLocationDistance) async throws -> [FoursquarePlace]
}

// Asks the place-search Edge Function for Foursquare places near a point. The Foursquare key stays in
// the function; the app only says what and where.
struct PlaceFactsRepository: PlaceFactsBackend {
    private var client: SupabaseClient { SupabaseService.client }
    static let maxRadius: CLLocationDistance = 100_000   // Foursquare's limit

    func places(matching query: String, near center: CLLocationCoordinate2D,
                radius: CLLocationDistance) async throws -> [FoursquarePlace] {
        try await SupabaseService.ensureSignedIn()
        let request = SearchRequest(query: query, latitude: center.latitude, longitude: center.longitude,
                                    radius: Int(min(max(radius, 1), Self.maxRadius).rounded()))
        return try await client.functions.invoke("place-search", options: FunctionInvokeOptions(body: request)) { data, _ in
            try Self.decode(data)
        }
    }

    // The function's answer: { "places": [{ name, latitude, longitude, facts }] }.
    static func decode(_ data: Data) throws -> [FoursquarePlace] {
        try JSONDecoder().decode(SearchResponse.self, from: data).places
    }

    private struct SearchRequest: Encodable {
        let query: String
        let latitude: Double
        let longitude: Double
        let radius: Int
    }

    private struct SearchResponse: Decodable {
        let places: [FoursquarePlace]
    }
}

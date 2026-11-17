//
//  FeedbackRepository.swift
//  RoadTripApp
//

import Foundation
import Supabase

// Reads and writes the signed-in user's visits and their thumbs up or down.
// Row Level Security on the database makes sure a user only ever gets their own.
struct FeedbackRepository {
    private var client: SupabaseClient { SupabaseService.client }

    func fetch() async throws -> [PlaceFeedback] {
        try await SupabaseService.ensureSignedIn()
        let rows: [FeedbackRecord] = try await client.from("place_feedback")
            .select("liked, visited_at, places(*)")
            .order("visited_at", ascending: false)
            .execute()
            .value
        return rows.map(\.feedback)
    }

    // Adds the place to `places` if it's new and sets the visit to exactly these values, in one call.
    func record(_ place: Place, liked: Bool?, visitedAt: Date) async throws {
        try await SupabaseService.ensureSignedIn()
        try await write(client.rpc("record_visit",
                                   params: RecordVisitParams(place: PlaceRecord(place), liked: liked, visitedAt: visitedAt)))
    }

    func remove(id: Place.ID) async throws {
        try await SupabaseService.ensureSignedIn()
        try await write(client.from("place_feedback").delete().eq("place_id", value: id))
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

// Everything FeedbackStore needs from the server. FeedbackRepository is the real one;
// tests use a fake so they run without a network.
@MainActor
protocol FeedbackBackend {
    func fetch() async throws -> [PlaceFeedback]
    func record(_ place: Place, liked: Bool?, visitedAt: Date) async throws
    func remove(id: Place.ID) async throws
}

extension FeedbackRepository: FeedbackBackend {}

// MARK: - Database records

// Mirrors place_feedback in supabase/migrations. It stays private to this file;
// the rest of the app only sees PlaceFeedback.
private struct FeedbackRecord: Decodable {
    let liked: Bool?
    let visitedAt: Date
    let places: PlaceRecord

    enum CodingKeys: String, CodingKey {
        case liked
        case visitedAt = "visited_at"
        case places
    }

    var feedback: PlaceFeedback {
        PlaceFeedback(place: places.place, liked: liked, visitedAt: visitedAt)
    }
}

// record_visit's arguments. `liked` is sent as null when there's no thumbs, instead of being left out,
// so the row ends up exactly as sent even if the function's default ever changes.
private struct RecordVisitParams: Encodable {
    let place: PlaceRecord
    let liked: Bool?
    let visitedAt: Date

    enum CodingKeys: String, CodingKey {
        case place, liked
        case visitedAt = "visited_at"
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(place, forKey: .place)
        try values.encode(liked, forKey: .liked)
        try values.encode(visitedAt, forKey: .visitedAt)
    }
}

//
//  SettingsRepository.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/26/26.
//

import Foundation
import Supabase

// Reads and writes the signed-in user's row in `user_settings`.
// The row is created by the database when the user signs up, so there's always one to update.
struct SettingsRepository {
    private var client: SupabaseClient { SupabaseService.client }

    func load() async throws -> UserSettings {
        try await SupabaseService.ensureSignedIn()
        return try await client.from("user_settings")
            .select("default_max_detour_minutes, avoid_tolls, favorites, avoid")
            .single()
            .execute()
            .value
    }

    func save(_ settings: UserSettings) async throws {
        try await SupabaseService.ensureSignedIn()
        let userID = try await client.auth.session.user.id
        // A PostgrestError means the database answered no. Any other error means the request didn't get through.
        do {
            try await client.from("user_settings")
                .update(settings)
                .eq("user_id", value: userID)
                .execute()
        } catch is PostgrestError {
            throw RefusedByDatabase()
        }
    }
}

// Everything SettingsStore needs from the server. SettingsRepository is the real one;
// tests use a fake so they run without a network.
@MainActor
protocol SettingsBackend {
    func load() async throws -> UserSettings
    func save(_ settings: UserSettings) async throws
}

extension SettingsRepository: SettingsBackend {}

//
//  SupabaseService.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/26/26.
//

import Foundation
import Supabase

// The app's one connection to the Supabase backend.
enum SupabaseService {
    static let client = SupabaseClient(supabaseURL: Secrets.supabaseURL, supabaseKey: Secrets.supabaseKey)

    // The sign-in in progress, so two screens loading at once share it
    // instead of each creating its own anonymous user.
    @MainActor private static var signInTask: Task<Void, Error>?

    // Signs in anonymously the first time, so every request belongs to a user and
    // Row Level Security can keep each user's data private. The session is saved in
    // the Keychain, so the same anonymous user comes back on the next launch.
    @MainActor static func ensureSignedIn() async throws {
        if client.auth.currentSession != nil { return }
        if let signInTask {
            return try await signInTask.value
        }
        let task = Task { _ = try await client.auth.signInAnonymously() }
        signInTask = task
        defer { signInTask = nil }
        try await task.value
    }
}

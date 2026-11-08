//
//  SettingsStore.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 11/2/26.
//

import Foundation
import Observation

// The user's settings, shared app-wide because search and routing depend on them.
// A copy stays on the phone, so they still work with no signal; changes made offline sync later.
@MainActor
@Observable
final class SettingsStore {
    var settings: UserSettings
    private(set) var isReady: Bool     // there are real values to show
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    private let repository = SettingsRepository()
    private let defaults: UserDefaults
    private var saveTask: Task<Void, Never>?
    private var syncedSettings: UserSettings?   // what the database has, to skip no-op saves

    private static let cacheKey = "cachedUserSettings"
    private static let unsyncedKey = "hasUnsyncedSettings"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let cached = defaults.data(forKey: Self.cacheKey)
            .flatMap { try? JSONDecoder().decode(UserSettings.self, from: $0) }
        settings = cached ?? UserSettings()
        isReady = cached != nil
    }

    private var hasUnsyncedChanges: Bool {
        get { defaults.bool(forKey: Self.unsyncedKey) }
        set { defaults.set(newValue, forKey: Self.unsyncedKey) }
    }

    func load() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            if hasUnsyncedChanges {
                try await repository.save(settings)
                hasUnsyncedChanges = false
                syncedSettings = settings
            } else {
                let loaded = try await repository.load()
                syncedSettings = loaded
                settings = loaded
            }
            cache()
            isReady = true
            errorMessage = nil
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = isReady ? "Offline. Showing the settings saved on this phone." : error.userMessage
        }
    }

    // Keeps the change on the phone right away, then waits for the
    // user to stop tapping (e.g. the detour stepper) before saving once.
    func scheduleSave() {
        guard isReady, settings != syncedSettings else { return }
        cache()
        hasUnsyncedChanges = true
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            let toSave = settings
            do {
                try await repository.save(toSave)
                syncedSettings = toSave
                hasUnsyncedChanges = settings != toSave
                errorMessage = nil
            } catch {
                errorMessage = "Saved on this phone. It will sync when you're back online."
            }
        }
    }

    private func cache() {
        defaults.set(try? JSONEncoder().encode(settings), forKey: Self.cacheKey)
    }
}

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
    // Change Favorites and Avoid only through addFavorite, addAvoid, and remove below. The
    // database refuses the whole row if a list breaks its rules, and that undoes the detour and tolls too.
    var settings: UserSettings
    private(set) var isReady: Bool     // there are real values to show
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    private let repository: any SettingsBackend
    private let defaults: UserDefaults
    private var saveTask: Task<Void, Never>?
    private var syncedSettings: UserSettings?   // what the database has, to skip no-op saves

    private static let cacheKey = "cachedUserSettings"
    private static let unsyncedKey = "hasUnsyncedSettings"

    init(repository: any SettingsBackend = SettingsRepository(), defaults: UserDefaults = .standard) {
        self.repository = repository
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
        // Without a copy on the phone (isReady), there's nothing real to send, only the defaults.
        if hasUnsyncedChanges, isReady {
            // This sends what a waiting save would, so that save isn't needed.
            saveTask?.cancel()
            await send(settings)
            return
        }
        do {
            let loaded = try await repository.load()
            syncedSettings = loaded
            settings = loaded
            cache()
            isReady = true
            errorMessage = nil
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = isReady ? "Offline. Showing the settings saved on this phone." : error.userMessage
        }
    }

    // When signal returns or the app reopens, so an unsent change or failed load gets another try.
    func retryIfNeeded() async {
        guard hasUnsyncedChanges || errorMessage != nil else { return }
        await load()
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
            await send(settings)
        }
    }

    // Favorites and Avoid. The rules are on UserSettings, so they match the database's checks.
    @discardableResult
    func addFavorite(_ word: String) -> WordListResult { add(word, to: .favorites) }

    @discardableResult
    func addAvoid(_ word: String) -> WordListResult { add(word, to: .avoid) }

    // Takes the word out of whichever list has it.
    func remove(_ word: String) {
        guard isReady else { return }
        settings.remove(word)
        scheduleSave()
    }

    // Before the first load there's nothing to add to, and load() would replace the change.
    private func add(_ word: String, to list: UserSettings.WordList) -> WordListResult {
        guard isReady else { return .rejected(.notLoaded) }
        let result = settings.add(word, to: list)
        scheduleSave()   // does nothing when the lists didn't change
        return result
    }

    private func send(_ toSave: UserSettings) async {
        do {
            try await repository.save(toSave)
            syncedSettings = toSave
            hasUnsyncedChanges = settings != toSave
            errorMessage = nil
        } catch is RefusedByDatabase {
            // Sending it again would fail the same way, so drop the change and show what Supabase has.
            hasUnsyncedChanges = false
            if let loaded = try? await repository.load() {
                syncedSettings = loaded
                settings = loaded
                cache()
                errorMessage = "Couldn't save that change, so your settings were put back."
            } else {
                errorMessage = "Couldn't save that change."
            }
        } catch {
            guard !Task.isCancelled else { return }   // a newer change replaced this save
            errorMessage = "Saved on this phone. It will sync when you're back online."
        }
    }

    private func cache() {
        defaults.set(try? JSONEncoder().encode(settings), forKey: Self.cacheKey)
    }
}

//
//  SettingsViewModel.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/12/26.
//

import Foundation
import Observation

@MainActor
@Observable
final class SettingsViewModel {
    var settings = UserSettings()
    private(set) var isLoaded = false
    var errorMessage: String?

    private let repository = SettingsRepository()
    private var saveTask: Task<Void, Never>?
    private var savedSettings: UserSettings?   // what the database has, to skip no-op saves

    func load() async {
        do {
            settings = try await repository.load()
            savedSettings = settings
            isLoaded = true
            errorMessage = nil
        } catch {
            errorMessage = "Couldn't load your settings."
        }
    }

    // Waits for the user to stop tapping (e.g. the detour stepper) before saving once.
    func scheduleSave() {
        guard isLoaded, settings != savedSettings else { return }
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            do {
                let toSave = settings
                try await repository.save(toSave)
                savedSettings = toSave
                errorMessage = nil
            } catch {
                errorMessage = "Couldn't save your settings."
            }
        }
    }
}

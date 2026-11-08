//
//  SavedPlacesStore.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/30/26.
//

import Foundation
import Observation

// The user's saved places, shared by every screen that shows or changes them:
// the list in the sheet, Place Detail's Save button, and their pins on the map.
// Changes show right away; if the database rejects one, the list reloads to match it.
@MainActor
@Observable
final class SavedPlacesStore {
    private(set) var places: [SavedPlace] = []
    private(set) var isLoading = false
    var errorMessage: String?

    private let repository = SavedPlacesRepository()

    // The most recent change sent to the database. Each new change waits for it,
    // so a quick Save → Remove → Save reaches the database in the order it was tapped.
    private var lastWrite: Task<Void, Never>?

    // Pinned first, then newest first.
    var pinnedFirst: [SavedPlace] {
        places.sorted { ($0.isPinned ? 0 : 1, $1.savedAt) < ($1.isPinned ? 0 : 1, $0.savedAt) }
    }

    func contains(_ id: Place.ID) -> Bool {
        places.contains { $0.id == id }
    }

    // Waits for changes still on their way first, so the list it loads includes them.
    func load() async {
        await lastWrite?.value
        await fetch()
    }

    // Search Home calls this when it appears, so a failed load or save doesn't leave its message up for good.
    func retryIfNeeded() async {
        guard errorMessage != nil, !isLoading else { return }
        await load()
    }

    func save(_ place: Place) {
        guard !contains(place.id) else { return }
        places.append(SavedPlace(place: place))
        write(failureMessage: "Couldn't save \(place.name).") { [repository] in
            try await repository.save(place)
        }
    }

    func remove(_ id: Place.ID) {
        places.removeAll { $0.id == id }
        write(failureMessage: "Couldn't remove the place.") { [repository] in
            try await repository.remove(id: id)
        }
    }

    // Place Detail's Save / Remove from Saved button.
    func toggle(_ place: Place) {
        if contains(place.id) {
            remove(place.id)
        } else {
            save(place)
        }
    }

    func setPinned(_ isPinned: Bool, for id: Place.ID) {
        guard let index = places.firstIndex(where: { $0.id == id }) else { return }
        places[index].isPinned = isPinned
        write(failureMessage: "Couldn't update the pin.") { [repository] in
            try await repository.setPinned(isPinned, id: id)
        }
    }

    private func fetch() async {
        isLoading = true
        defer { isLoading = false }
        do {
            places = try await repository.fetch()
            errorMessage = nil
        } catch {
            errorMessage = "Couldn't load saved places."
        }
    }

    // Sends one change after the ones before it. If it fails, the list reloads to match the database.
    private func write(failureMessage: String, _ change: @escaping @MainActor () async throws -> Void) {
        let previous = lastWrite
        lastWrite = Task {
            await previous?.value
            do {
                try await change()
            } catch {
                await fetch()   // not load(): that would wait for this same write
                errorMessage = failureMessage
            }
        }
    }
}

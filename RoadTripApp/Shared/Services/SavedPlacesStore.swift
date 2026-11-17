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
//
// Works with no signal: a SyncedList keeps the phone's copy and the changes waiting to sync.
// Reading `places` here reads the list's `items`, so SwiftUI still sees every change.
@MainActor
@Observable
final class SavedPlacesStore {
    private let list: SyncedList<PendingChange>

    init(repository: any SavedPlacesBackend = SavedPlacesRepository(),
         directory: URL = .applicationSupportDirectory) {
        // The closures hold the repository, not the store, so the list doesn't keep the store alive.
        list = SyncedList(fileName: "saved-places",
                          directory: directory,
                          offlineMessage: "Offline. Showing the places saved on this phone.",
                          fetch: { try await repository.fetch() },
                          send: { change in try await change.send(to: repository) })
    }

    var places: [SavedPlace] { list.items }
    var isLoading: Bool { list.isLoading }
    var errorMessage: String? {
        get { list.errorMessage }
        set { list.errorMessage = newValue }
    }

    // Pinned first, then newest first.
    var pinnedFirst: [SavedPlace] {
        places.sorted { ($0.isPinned ? 0 : 1, $1.savedAt) < ($1.isPinned ? 0 : 1, $0.savedAt) }
    }

    func contains(_ id: Place.ID) -> Bool {
        places.contains { $0.id == id }
    }

    // Sends changes still waiting, then refreshes from Supabase.
    func load() async {
        await list.load()
    }

    // Search Home calls this when it appears, so a failed load or unsent change gets another try.
    func retryIfNeeded() async {
        await list.retryIfNeeded()
    }

    func save(_ place: Place) {
        guard !contains(place.id) else { return }
        list.record(.save(SavedPlace(place: place)))
    }

    func remove(_ id: Place.ID) {
        list.record(.remove(id))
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
        guard contains(id) else { return }
        list.record(.setPinned(isPinned, id: id))
    }
}

// One change to the saved list. Each is safe to send twice: saving a saved place,
// removing a missing one, or setting a pin to the value it has changes nothing.
// The phone's file stores these by case name, so renaming a case would strand unsent changes.
private enum PendingChange: SyncedListChange {
    case save(SavedPlace)
    case remove(Place.ID)
    case setPinned(Bool, id: Place.ID)

    func apply(to places: inout [SavedPlace]) {
        switch self {
        case .save(let saved):
            if !places.contains(where: { $0.id == saved.id }) {
                places.append(saved)
            }
        case .remove(let id):
            places.removeAll { $0.id == id }
        case .setPinned(let isPinned, let id):
            if let index = places.firstIndex(where: { $0.id == id }) {
                places[index].isPinned = isPinned
            }
        }
    }

    var failureMessage: String {
        switch self {
        case .save(let saved): return "Couldn't save \(saved.place.name)."
        case .remove: return "Couldn't remove the place."
        case .setPinned: return "Couldn't update the pin."
        }
    }

    @MainActor
    func send(to repository: any SavedPlacesBackend) async throws {
        switch self {
        case .save(let saved):
            try await repository.save(saved.place)
        case .remove(let id):
            try await repository.remove(id: id)
        case .setPinned(let isPinned, let id):
            try await repository.setPinned(isPinned, id: id)
        }
    }
}

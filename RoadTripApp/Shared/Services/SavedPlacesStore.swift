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
// A copy stays on the phone, so the list shows right away and works with no signal.
// Each change shows immediately and waits in `pending` until Supabase accepts it, so a change
// made offline still syncs later, even after the app closes. Supabase's list wins whenever the two disagree.
@MainActor
@Observable
final class SavedPlacesStore {
    private(set) var places: [SavedPlace] = []
    private(set) var isLoading = false
    var errorMessage: String?

    // Changes Supabase hasn't accepted yet, oldest first.
    private var pending: [PendingChange] = []
    private var sending: Task<Void, Never>?

    private let repository: any SavedPlacesBackend
    private let file: LocalFile<Cache>

    private static let waitingMessage = "Your changes are saved on this phone and will sync when you're back online."

    init(repository: any SavedPlacesBackend = SavedPlacesRepository(),
         directory: URL = .applicationSupportDirectory) {
        self.repository = repository
        file = LocalFile(name: "saved-places", directory: directory)
        if let cache = file.read() {
            places = cache.places
            pending = cache.pending
        }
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
        isLoading = true
        defer { isLoading = false }
        errorMessage = nil
        await sync().value
        // Still offline: keep showing the phone's copy. A fetch now would fail too.
        guard pending.isEmpty else { return }
        do {
            try await refresh()
        } catch {
            errorMessage = places.isEmpty ? error.userMessage : "Offline. Showing the places saved on this phone."
        }
    }

    // Search Home calls this when it appears, so a failed load or unsent change gets another try.
    func retryIfNeeded() async {
        guard errorMessage != nil || !pending.isEmpty, !isLoading else { return }
        await load()
    }

    func save(_ place: Place) {
        guard !contains(place.id) else { return }
        record(.save(SavedPlace(place: place)))
    }

    func remove(_ id: Place.ID) {
        record(.remove(id))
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
        record(.setPinned(isPinned, id: id))
    }

    // Shows the change now, keeps it on the phone, then sends it.
    private func record(_ change: PendingChange) {
        change.apply(to: &places)
        pending.append(change)
        persist()
        sync()
    }

    // Starts sending waiting changes, or joins the send already running,
    // so changes reach Supabase one at a time and in the order they were made.
    @discardableResult
    private func sync() -> Task<Void, Never> {
        if let sending { return sending }
        let task = Task {
            await sendPending()
            sending = nil
        }
        sending = task
        return task
    }

    // A change leaves `pending` only once Supabase accepts it, so nothing is lost
    // if the signal drops or the app closes partway through.
    private func sendPending() async {
        while let change = pending.first {
            do {
                try await send(change)
            } catch is RefusedByDatabase {
                // Sending it again would fail the same way, so drop it and show what Supabase has.
                pending.removeFirst()
                persist()
                try? await refresh()
                errorMessage = change.failureMessage
                continue
            } catch {
                errorMessage = Self.waitingMessage
                return
            }
            pending.removeFirst()
            persist()
        }
        // Everything reached Supabase, so the "waiting to sync" note no longer applies.
        if errorMessage == Self.waitingMessage {
            errorMessage = nil
        }
    }

    private func send(_ change: PendingChange) async throws {
        switch change {
        case .save(let saved):
            try await repository.save(saved.place)
        case .remove(let id):
            try await repository.remove(id: id)
        case .setPinned(let isPinned, let id):
            try await repository.setPinned(isPinned, id: id)
        }
    }

    // Supabase's list with the changes it hasn't received yet applied on top,
    // so a place saved offline doesn't disappear when the list refreshes.
    private func refresh() async throws {
        var fresh = try await repository.fetch()
        for change in pending {
            change.apply(to: &fresh)
        }
        places = fresh
        persist()
    }

    private func persist() {
        file.write(Cache(places: places, pending: pending))
    }
}

// What's kept on the phone between launches.
private struct Cache: Codable {
    var places: [SavedPlace]
    var pending: [PendingChange]
}

// One change to the saved list. Each is safe to send twice: saving a saved place,
// removing a missing one, or setting a pin to the value it has changes nothing.
private enum PendingChange: Codable {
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
}

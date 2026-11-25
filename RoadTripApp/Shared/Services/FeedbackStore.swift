//
//  FeedbackStore.swift
//  RoadTripApp
//

import Foundation
import Observation

// Places the user went to, with an optional thumbs up or down. Place Detail's Like and Dislike
// buttons and the Visited list change it; ranking reads it.
//
// Works with no signal: a SyncedList keeps the phone's copy and the changes waiting to sync.
// Reading `visits` here reads the list's `items`, so SwiftUI still sees every change.
@MainActor
@Observable
final class FeedbackStore {
    private let list: SyncedList<PendingChange>

    init(repository: any FeedbackBackend = FeedbackRepository(),
         directory: URL = .applicationSupportDirectory) {
        // The closures hold the repository, not the store, so the list doesn't keep the store alive.
        list = SyncedList(fileName: "place-feedback",
                          directory: directory,
                          offlineMessage: "Offline. Showing the visits saved on this phone.",
                          fetch: { try await repository.fetch() },
                          send: { change in try await change.send(to: repository) })
    }

    // Every visit, in no set order. Ranking takes this as is.
    var visits: [PlaceFeedback] { list.items }
    var isLoading: Bool { list.isLoading }
    var errorMessage: String? {
        get { list.errorMessage }
        set { list.errorMessage = newValue }
    }

    // For the Visited list.
    var newestFirst: [PlaceFeedback] {
        visits.sorted { $0.visitedAt > $1.visitedAt }
    }

    func feedback(for id: Place.ID) -> PlaceFeedback? {
        visits.first { $0.id == id }
    }

    // Sends changes still waiting, then refreshes from Supabase.
    func load() async {
        await list.load()
    }

    // Search Home calls this when it appears, so a failed load or unsent change gets another try.
    func retryIfNeeded() async {
        await list.retryIfNeeded()
    }

    // "Been here." Going again moves it to the top of the list and keeps the thumbs.
    func markVisited(_ place: Place) {
        list.record(.visit(PlaceFeedback(place: place, liked: feedback(for: place.id)?.liked, visitedAt: .now)))
    }

    // Thumbs up (true), down (false), or none (nil). Marks the place visited if it isn't yet;
    // otherwise keeps when it was visited, so rating an old stop doesn't move it to the top.
    func setLiked(_ liked: Bool?, for place: Place) {
        let existing = feedback(for: place.id)
        if let existing, existing.liked == liked { return }
        list.record(.visit(PlaceFeedback(place: place, liked: liked, visitedAt: existing?.visitedAt ?? .now)))
    }

    // A thumbs button: tapping the thumb that's already set clears it. The Visited list's swipe
    // and Place Detail's Like and Dislike buttons both use this, so they behave the same.
    func toggleLiked(_ liked: Bool, for place: Place) {
        setLiked(feedback(for: place.id)?.liked == liked ? nil : liked, for: place)
    }

    func remove(_ id: Place.ID) {
        guard feedback(for: id) != nil else { return }
        list.record(.remove(id))
    }
}

// One change to the visits. Each is safe to send twice: a visit sets the row to exactly
// its values, and removing a missing row changes nothing.
// The phone's file stores these by case name, so renaming a case would strand unsent changes.
private enum PendingChange: SyncedListChange {
    case visit(PlaceFeedback)
    case remove(Place.ID)

    func apply(to visits: inout [PlaceFeedback]) {
        switch self {
        case .visit(let feedback):
            if let index = visits.firstIndex(where: { $0.id == feedback.id }) {
                visits[index] = feedback
            } else {
                visits.append(feedback)
            }
        case .remove(let id):
            visits.removeAll { $0.id == id }
        }
    }

    var failureMessage: String {
        switch self {
        case .visit(let feedback): return "Couldn't save your visit to \(feedback.place.name)."
        case .remove: return "Couldn't remove the visit."
        }
    }

    @MainActor
    func send(to repository: any FeedbackBackend) async throws {
        switch self {
        case .visit(let feedback):
            try await repository.record(feedback.place, liked: feedback.liked, visitedAt: feedback.visitedAt)
        case .remove(let id):
            try await repository.remove(id: id)
        }
    }
}

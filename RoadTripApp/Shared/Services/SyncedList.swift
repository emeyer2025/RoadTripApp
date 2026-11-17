//
//  SyncedList.swift
//  RoadTripApp
//

import Foundation
import Observation

// A list kept both on the phone and in Supabase, for any store that has to work with no signal.
// SavedPlacesStore uses one, and the visited-places store will too.
//
// A copy stays on the phone, so the list shows right away and works with no signal.
// Each change shows immediately and waits in `pending` until Supabase accepts it, so a change
// made offline still syncs later, even after the app closes. Supabase's list wins whenever the two disagree.
//
// The store passes in what's specific to it: its file name, its offline message,
// how to fetch the list, and how to send one change.
@MainActor
@Observable
final class SyncedList<Change: SyncedListChange> {
    typealias Item = Change.Item

    private(set) var items: [Item] = []
    private(set) var isLoading = false
    var errorMessage: String?

    // Changes Supabase hasn't accepted yet, oldest first.
    private(set) var pending: [Change] = []
    private var sending: Task<Void, Never>?

    private let file: LocalFile<Stored>
    private let offlineMessage: String
    private let fetch: @MainActor () async throws -> [Item]
    private let send: @MainActor (Change) async throws -> Void

    // `offlineMessage` shows when a refresh fails but the phone's copy has something to show.
    init(fileName: String,
         directory: URL,
         offlineMessage: String,
         fetch: @escaping @MainActor () async throws -> [Item],
         send: @escaping @MainActor (Change) async throws -> Void) {
        file = LocalFile(name: fileName, directory: directory)
        self.offlineMessage = offlineMessage
        self.fetch = fetch
        self.send = send
        if let stored = file.read() {
            items = stored.items
            pending = stored.pending
        }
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
            errorMessage = items.isEmpty ? error.userMessage : offlineMessage
        }
    }

    // For a screen's appearance, so a failed load or unsent change gets another try.
    func retryIfNeeded() async {
        guard errorMessage != nil || !pending.isEmpty, !isLoading else { return }
        await load()
    }

    // Shows the change now, keeps it on the phone, then sends it.
    func record(_ change: Change) {
        change.apply(to: &items)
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
                errorMessage = waitingMessage
                return
            }
            pending.removeFirst()
            persist()
        }
        // Everything reached Supabase, so the "waiting to sync" note no longer applies.
        if errorMessage == waitingMessage {
            errorMessage = nil
        }
    }

    // Supabase's list with the changes it hasn't received yet applied on top,
    // so something changed offline doesn't disappear when the list refreshes.
    private func refresh() async throws {
        var fresh = try await fetch()
        for change in pending {
            change.apply(to: &fresh)
        }
        items = fresh
        persist()
    }

    private func persist() {
        file.write(Stored(items: items, pending: pending))
    }

    // What's kept on the phone between launches.
    private struct Stored: Codable {
        var items: [Item]
        var pending: [Change]

        init(items: [Item], pending: [Change]) {
            self.items = items
            self.pending = pending
        }

        private enum CodingKeys: String, CodingKey {
            case items, pending
            case places   // saved-places.json before November 17, 2026
        }

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            items = try values.decodeIfPresent([Item].self, forKey: .items)
                ?? values.decode([Item].self, forKey: .places)
            pending = try values.decode([Change].self, forKey: .pending)
        }

        func encode(to encoder: Encoder) throws {
            var values = encoder.container(keyedBy: CodingKeys.self)
            try values.encode(items, forKey: .items)
            try values.encode(pending, forKey: .pending)
        }
    }
}

// Static stored properties aren't allowed in generic types, so this lives outside the class.
private let waitingMessage = "Your changes are saved on this phone and will sync when you're back online."

// One change to a SyncedList. It's kept on the phone until sent, so it must be Codable,
// and it should be safe to send twice: the app can close after Supabase accepts it but before it leaves `pending`.
protocol SyncedListChange: Codable {
    associatedtype Item: Codable

    // Shows the change on a list: the phone's copy right away, and Supabase's list on refresh until it's sent.
    func apply(to items: inout [Item])

    // Shown when the database refuses the change.
    var failureMessage: String { get }
}

//
//  Timeout.swift
//  RoadTripApp
//

import Foundation

struct TimedOut: LocalizedError {
    var errorDescription: String? { "This is taking too long. Try again." }
}

// Runs `work`, or throws TimedOut after `limit`. The work is cancelled when time runs out.
// The group still waits for it to stop, so `work` must respond to cancellation (the model does).
func withTimeout<T: Sendable>(_ limit: Duration, _ work: @escaping @Sendable () async throws -> T) async throws -> T {
    try await withThrowingTaskGroup(of: T.self) { group in
        group.addTask { try await work() }
        group.addTask {
            try await Task.sleep(for: limit)
            throw TimedOut()
        }
        defer { group.cancelAll() }
        guard let first = try await group.next() else { throw TimedOut() }
        return first
    }
}

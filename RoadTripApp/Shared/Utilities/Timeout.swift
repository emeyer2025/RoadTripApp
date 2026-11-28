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

// Like withTimeout, but answers at the limit even if `work` ignores cancellation, so a network call
// stuck waiting (on a sign-in refresh, say) can't hold up a search. The late work is cancelled and
// its answer dropped.
func withDeadline<T: Sendable>(_ limit: Duration, _ work: @escaping @Sendable () async throws -> T) async throws -> T {
    let once = Once<T>()
    let worker = Task {
        do { once.finish(.success(try await work())) } catch { once.finish(.failure(error)) }
    }
    let timer = Task {
        try await Task.sleep(for: limit)
        worker.cancel()
        once.finish(.failure(TimedOut()))
    }
    defer { timer.cancel() }
    return try await withTaskCancellationHandler {
        try await withCheckedThrowingContinuation { once.wait($0) }
    } onCancel: {
        worker.cancel()
        once.finish(.failure(CancellationError()))
    }
}

// Hands back the first result only. One that arrives before anyone waits is kept for them.
private final class Once<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var result: Result<T, Error>?
    private var continuation: CheckedContinuation<T, Error>?

    func wait(_ continuation: CheckedContinuation<T, Error>) {
        lock.lock()
        if let result {
            lock.unlock()
            continuation.resume(with: result)
        } else {
            self.continuation = continuation
            lock.unlock()
        }
    }

    func finish(_ result: Result<T, Error>) {
        lock.lock()
        guard self.result == nil else { lock.unlock(); return }
        self.result = result
        let waiting = continuation
        continuation = nil
        lock.unlock()
        waiting?.resume(with: result)
    }
}

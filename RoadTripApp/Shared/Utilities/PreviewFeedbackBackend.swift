//
//  PreviewFeedbackBackend.swift
//  RoadTripApp
//

#if DEBUG
import Foundation

// Stands in for Supabase so each preview of visits shows one state.
// The Visited list and Place Detail's Like and Dislike buttons both use it.
struct PreviewFeedbackBackend: FeedbackBackend {
    var rows: [PlaceFeedback] = []
    var fails = false
    var hangs = false

    func fetch() async throws -> [PlaceFeedback] {
        if hangs { try await Task.sleep(for: .seconds(3600)) }
        if fails { throw URLError(.notConnectedToInternet) }
        return rows
    }
    func record(_ place: Place, liked: Bool?, visitedAt: Date) async throws {}
    func remove(id: Place.ID) async throws {}
}

extension FeedbackStore {
    // A fresh folder so a preview never reads or writes the app's real file.
    static func preview(_ backend: PreviewFeedbackBackend) -> FeedbackStore {
        FeedbackStore(repository: backend,
                      directory: FileManager.default.temporaryDirectory.appending(path: "FeedbackPreview-\(UUID())"))
    }
}
#endif

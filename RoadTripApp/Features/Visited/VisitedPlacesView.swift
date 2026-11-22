//
//  VisitedPlacesView.swift
//  RoadTripApp
//

import SwiftUI

// Places you've been, newest first, with your thumbs up or down.
// Opened from Settings, next to Favorites and Avoid, since visits tune ranking the same way.
// Tapping a place closes Settings and shows it on the map.
struct VisitedPlacesView: View {
    @Environment(FeedbackStore.self) private var feedback
    @Environment(MapHomeViewModel.self) private var model

    var body: some View {
        let visits = feedback.newestFirst
        List {
            if let message = feedback.errorMessage {
                RetryRow(message: message) {
                    Task { await feedback.load() }
                }
            }

            if visits.isEmpty && feedback.isLoading {
                PlaceRowSkeleton()
                PlaceRowSkeleton()
                PlaceRowSkeleton()
            }

            Section {
                ForEach(visits) { visit in
                    Button {
                        model.show(visit.place)
                    } label: {
                        VisitRow(visit: visit)
                    }
                    // Rating from the list, so several old stops don't each mean reopening Settings.
                    // Swiping the thumb that's already set clears it.
                    .swipeActions(edge: .leading) {
                        Button {
                            feedback.toggleLiked(true, for: visit.place)
                        } label: {
                            Label(visit.liked == true ? "Clear" : "Thumbs Up", systemImage: "hand.thumbsup")
                        }
                        .tint(.green)
                        Button {
                            feedback.toggleLiked(false, for: visit.place)
                        } label: {
                            Label(visit.liked == false ? "Clear" : "Thumbs Down", systemImage: "hand.thumbsdown")
                        }
                        .tint(.orange)
                    }
                    // .onDelete stops working once a row has swipeActions, so delete is one too.
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            feedback.remove(visit.id)
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
            } footer: {
                // Deleting a 👎 visit brings that place back into results, so say so.
                if !visits.isEmpty {
                    Text("Deleting a visit also removes its 👍 or 👎.")
                }
            }
        }
        .overlay {
            if visits.isEmpty && !feedback.isLoading && feedback.errorMessage == nil {
                ContentUnavailableView("No Visited Places Yet", systemImage: "checkmark.circle",
                                       description: Text("Places you mark as visited will show here."))
            }
        }
        .navigationTitle("Visited Places")
        .refreshable {
            await feedback.load()
        }
        // Settings opens over Search Home, so Search Home's retry doesn't run again; try here too.
        .task {
            await feedback.retryIfNeeded()
        }
    }
}

// One visit: the place, when you were there, and your thumbs.
private struct VisitRow: View {
    let visit: PlaceFeedback

    var body: some View {
        HStack {
            PlaceRow(title: visit.place.name, subtitle: subtitle, systemImage: visit.place.icon)
            Spacer()
            if let liked = visit.liked {
                Image(systemName: liked ? "hand.thumbsup.fill" : "hand.thumbsdown.fill")
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(liked ? "Liked" : "Disliked")
            }
        }
    }

    // The address tells two locations of a chain apart.
    private var subtitle: String {
        let date = visit.visitedAt.formatted(date: .abbreviated, time: .omitted)
        guard let address = visit.place.address, !address.isEmpty else { return date }
        return "\(date) · \(address)"
    }
}

#if DEBUG
// Stands in for Supabase so each preview shows one state.
private struct VisitedPreviewBackend: FeedbackBackend {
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

@MainActor
private func previewStore(_ backend: VisitedPreviewBackend) -> FeedbackStore {
    // A fresh folder so the preview never reads or writes the app's real file.
    FeedbackStore(repository: backend,
                  directory: FileManager.default.temporaryDirectory.appending(path: "VisitedPreview-\(UUID())"))
}

private let previewVisits: [PlaceFeedback] = PlaceFeedback.samples.enumerated().map { index, visit in
    var visit = visit
    visit.visitedAt = .now.addingTimeInterval(Double(index) * -4 * 86_400)
    return visit
}

// The preview store goes inside .previewEnvironment(), because the environment value
// closest to the view wins; outside, the default store would replace it.
#Preview("Visits") {
    @Previewable @State var feedback = previewStore(VisitedPreviewBackend(rows: previewVisits))
    NavigationStack { VisitedPlacesView() }
        .environment(feedback)
        .previewEnvironment()
        .task { await feedback.load() }
}

#Preview("Loading") {
    @Previewable @State var feedback = previewStore(VisitedPreviewBackend(hangs: true))
    NavigationStack { VisitedPlacesView() }
        .environment(feedback)
        .previewEnvironment()
        .task { await feedback.load() }
}

#Preview("Empty") {
    @Previewable @State var feedback = previewStore(VisitedPreviewBackend())
    NavigationStack { VisitedPlacesView() }
        .environment(feedback)
        .previewEnvironment()
        .task { await feedback.load() }
}

#Preview("Error") {
    @Previewable @State var feedback = previewStore(VisitedPreviewBackend(fails: true))
    NavigationStack { VisitedPlacesView() }
        .environment(feedback)
        .previewEnvironment()
        .task { await feedback.load() }
}
#endif

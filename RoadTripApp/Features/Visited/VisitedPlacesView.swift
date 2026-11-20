//
//  VisitedPlacesView.swift
//  RoadTripApp
//

import SwiftUI

// Places you've been, newest first, with your thumbs up or down.
// Opened from Settings, next to Favorites and Avoid, since visits tune ranking the same way.
// A placeholder for now: Task 1 fills it in from FeedbackStore (newestFirst, setLiked, remove).
// Tapping a place should call MapHomeViewModel.show(_:), which also closes Settings.
struct VisitedPlacesView: View {
    var body: some View {
        ContentUnavailableView("No Visited Places Yet", systemImage: "checkmark.circle",
                               description: Text("Places you mark as visited will show here."))
            .navigationTitle("Visited Places")
    }
}

#Preview {
    NavigationStack {
        VisitedPlacesView()
    }
    .previewEnvironment()
}

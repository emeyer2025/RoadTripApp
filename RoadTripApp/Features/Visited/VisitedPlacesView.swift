//
//  VisitedPlacesView.swift
//  RoadTripApp
//

import SwiftUI

// Places you've been, newest first, with your thumbs up or down.
// A placeholder for now: Task 1 fills it in from FeedbackStore (newestFirst, setLiked, remove).
struct VisitedPlacesView: View {
    var body: some View {
        ContentUnavailableView("No Visited Places Yet", systemImage: "checkmark.circle",
                               description: Text("Places you mark as visited will show here."))
            .navigationTitle("Visited")
    }
}

#Preview {
    NavigationStack {
        VisitedPlacesView()
    }
    .previewEnvironment()
}

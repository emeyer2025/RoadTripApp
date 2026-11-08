//
//  PlaceDetailView.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/12/26.
//

import SwiftUI

// Full info for one stop, with actions to add it or get directions.
struct PlaceDetailView: View {
    @State private var viewModel: PlaceDetailViewModel
    @Environment(SavedPlacesStore.self) private var savedPlaces

    init(recommendation: Recommendation) {
        _viewModel = State(initialValue: PlaceDetailViewModel(recommendation: recommendation))
    }

    var body: some View {
        List {
            RecommendationCard(recommendation: viewModel.recommendation)

            // TODO: hours, rating, phone number, photos

            Section {
                let isSaved = viewModel.isSaved(in: savedPlaces)
                Button(isSaved ? "Remove from Saved" : "Save",
                       systemImage: isSaved ? "bookmark.fill" : "bookmark") {
                    viewModel.toggleSaved(in: savedPlaces)
                }
                Button(viewModel.isAddedToTrip ? "Remove from Trip" : "Add to Trip") {
                    viewModel.toggleAddedToTrip()
                }
                Button("Directions in Apple Maps") {
                    viewModel.openInMaps()
                }
            }
        }
        .navigationTitle(viewModel.place.name)
    }
}

#Preview {
    NavigationStack {
        PlaceDetailView(recommendation: Recommendation.samples[0])
    }
    .previewEnvironment()
}

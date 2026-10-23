//
//  StopDetailView.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/12/26.
//

import SwiftUI

// Full info for one stop, with actions to add it or get directions.
struct StopDetailView: View {
    @State private var viewModel: StopDetailViewModel

    init(recommendation: Recommendation) {
        _viewModel = State(initialValue: StopDetailViewModel(recommendation: recommendation))
    }

    var body: some View {
        List {
            RecommendationCard(recommendation: viewModel.recommendation)

            // TODO: hours, rating, phone number, photos

            Section {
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
        StopDetailView(recommendation: Recommendation.samples[0])
    }
}

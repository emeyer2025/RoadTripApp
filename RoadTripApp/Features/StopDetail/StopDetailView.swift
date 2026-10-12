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

    init(stop: Stop) {
        _viewModel = State(initialValue: StopDetailViewModel(stop: stop))
    }

    var body: some View {
        List {
            StopCard(stop: viewModel.stop)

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
        .navigationTitle(viewModel.stop.name)
    }
}

#Preview {
    NavigationStack {
        StopDetailView(stop: Stop.samples[0])
    }
}

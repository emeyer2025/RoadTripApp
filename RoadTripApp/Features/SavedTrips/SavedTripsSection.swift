//
//  SavedTripsSection.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/12/26.
//

import SwiftUI

// The user's saved trips, shown as a section in the map's bottom sheet.
struct SavedTripsSection: View {
    @State private var viewModel = SavedTripsViewModel()

    var body: some View {
        Section {
            if let message = viewModel.errorMessage {
                Label(message, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.secondary)
            } else if viewModel.trips.isEmpty && !viewModel.isLoading {
                Text("No saved trips yet")
                    .foregroundStyle(.secondary)
            }
            ForEach(viewModel.trips) { trip in
                // TODO: open the trip by loading trip.destinations into TripSession
                PlaceRow(title: trip.name,
                         subtitle: trip.summary,
                         systemImage: "bookmark.fill")
            }
            .onDelete(perform: viewModel.delete)
        } header: {
            HStack {
                Text("Saved Trips")
                if viewModel.isLoading {
                    ProgressView()
                }
            }
        }
        .task {
            await viewModel.load()
        }
    }
}

#Preview {
    List {
        SavedTripsSection()
    }
}

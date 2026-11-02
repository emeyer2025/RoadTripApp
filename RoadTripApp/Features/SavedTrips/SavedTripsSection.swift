//
//  SavedTripsSection.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/12/26.
//

import SwiftUI

// The user's saved trips, shown as a section in the map's bottom sheet.
struct SavedTripsSection: View {
    let viewModel: SavedTripsViewModel
    var onOpen: (Trip) -> Void

    var body: some View {
        Section {
            if let message = viewModel.errorMessage {
                RetryRow(message: message, retry: reload)
            } else if viewModel.isShowingOfflineCopy {
                RetryRow(message: "Offline. Showing your last saved copy.", retry: reload)
            }

            if viewModel.trips.isEmpty {
                if viewModel.isLoading {
                    PlaceRowSkeleton()
                    PlaceRowSkeleton()
                } else if viewModel.errorMessage == nil {
                    Text("No saved trips yet")
                        .foregroundStyle(.secondary)
                }
            }

            ForEach(viewModel.trips) { trip in
                Button {
                    onOpen(trip)
                } label: {
                    PlaceRow(title: trip.name,
                             subtitle: trip.summary,
                             systemImage: "bookmark.fill")
                }
                .buttonStyle(.plain)
            }
            .onDelete(perform: viewModel.delete)
        } header: {
            HStack {
                Text("Saved Trips")
                if viewModel.isLoading && !viewModel.trips.isEmpty {
                    ProgressView().controlSize(.mini)
                }
            }
        }
    }

    private func reload() {
        Task { await viewModel.load() }
    }
}

#Preview {
    List {
        SavedTripsSection(viewModel: SavedTripsViewModel()) { _ in }
    }
}

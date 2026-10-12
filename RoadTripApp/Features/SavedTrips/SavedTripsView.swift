//
//  SavedTripsView.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/12/26.
//

import SwiftUI

// List of trips the user has saved.
struct SavedTripsView: View {
    @State private var viewModel = SavedTripsViewModel()

    var body: some View {
        List {
            ForEach(viewModel.trips) { trip in
                NavigationLink(value: trip.id) {
                    VStack(alignment: .leading) {
                        Text(trip.name).font(.headline)
                        Text("\(trip.originName) → \(trip.destinationName)")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .onDelete(perform: viewModel.delete)
        }
        .overlay {
            if viewModel.trips.isEmpty {
                ContentUnavailableView("No Saved Trips", systemImage: "bookmark")
            }
        }
        .navigationTitle("Saved Trips")
        .navigationDestination(for: Trip.ID.self) { _ in
            // TODO: open TripMapView for this trip
            TripMapView()
        }
    }
}

#Preview {
    NavigationStack {
        SavedTripsView()
    }
}

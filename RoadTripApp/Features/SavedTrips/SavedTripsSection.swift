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
        Section("Saved Trips") {
            if viewModel.trips.isEmpty {
                Text("No saved trips yet")
                    .foregroundStyle(.secondary)
            }
            ForEach(viewModel.trips) { trip in
                // TODO: open the trip once Trip stores its waypoints
                PlaceRow(title: trip.name,
                         subtitle: "\(trip.originName) → \(trip.destinationName)",
                         systemImage: "bookmark.fill")
            }
            .onDelete(perform: viewModel.delete)
        }
    }
}

#Preview {
    List {
        SavedTripsSection()
    }
}

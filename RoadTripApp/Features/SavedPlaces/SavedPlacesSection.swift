//
//  SavedPlacesSection.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/30/26.
//

import SwiftUI

// The user's saved places, shown as a section in the map's bottom sheet. Pinned ones first.
struct SavedPlacesSection: View {
    @Environment(SavedPlacesStore.self) private var savedPlaces
    @Environment(MapHomeViewModel.self) private var model

    var body: some View {
        let places = savedPlaces.pinnedFirst
        Section {
            if let message = savedPlaces.errorMessage {
                RetryRow(message: message) {
                    Task { await savedPlaces.load() }
                }
            }

            if places.isEmpty {
                if savedPlaces.isLoading {
                    PlaceRowSkeleton()
                    PlaceRowSkeleton()
                } else if savedPlaces.errorMessage == nil {
                    Text("No saved places yet")
                        .foregroundStyle(.secondary)
                }
            }

            ForEach(places) { saved in
                Button {
                    model.show(saved.place)
                } label: {
                    PlaceRow(title: saved.place.name,
                             subtitle: saved.place.address,
                             systemImage: saved.isPinned ? "pin.fill" : saved.place.icon)
                }
            }
            .onDelete { offsets in
                for index in offsets {
                    savedPlaces.remove(places[index].id)
                }
            }
        } header: {
            HStack {
                Text("Saved Places")
                if savedPlaces.isLoading && !places.isEmpty {
                    ProgressView().controlSize(.mini)
                }
            }
        }
    }
}

#Preview {
    List {
        SavedPlacesSection()
    }
    .previewEnvironment()
}

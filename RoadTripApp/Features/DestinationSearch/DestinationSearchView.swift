//
//  DestinationSearchView.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/12/26.
//

import SwiftUI
import MapKit

// Search-as-you-type for the trip destination.
struct DestinationSearchView: View {
    var onSelect: (MKMapItem) -> Void

    @State private var viewModel: DestinationSearchViewModel
    @Environment(\.dismiss) private var dismiss

    init(region: MKCoordinateRegion?, onSelect: @escaping (MKMapItem) -> Void) {
        self.onSelect = onSelect
        _viewModel = State(initialValue: DestinationSearchViewModel(region: region))
    }

    var body: some View {
        List {
            if let message = viewModel.errorMessage {
                if let failed = viewModel.failed {
                    RetryRow(message: message) { choose(failed) }
                } else {
                    Label(message, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.secondary)
                }
            } else if viewModel.suggestionsDidFail {
                Label("Suggestions aren't available right now.", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.secondary)
            }

            if viewModel.choices.isEmpty {
                ForEach(viewModel.suggestions, id: \.self) { suggestion in
                    Button {
                        choose(suggestion)
                    } label: {
                        HStack {
                            PlaceRow(title: suggestion.title, subtitle: suggestion.subtitle)
                            Spacer()
                            if viewModel.resolving == suggestion {
                                ProgressView()
                            }
                        }
                    }
                    .disabled(viewModel.resolving != nil)
                }
            } else {
                ForEach(viewModel.choices, id: \.self) { item in
                    Button {
                        onSelect(item)
                    } label: {
                        PlaceRow(title: item.name ?? "Unnamed place", subtitle: item.placemark.title)
                    }
                }
            }
        }
        .searchable(text: $viewModel.query, prompt: "Where to?")
        .navigationTitle("Destination")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
        }
    }

    private func choose(_ suggestion: MKLocalSearchCompletion) {
        Task {
            if let item = await viewModel.resolve(suggestion) {
                onSelect(item)
            }
        }
    }
}

#Preview {
    NavigationStack {
        DestinationSearchView(region: nil) { _ in }
    }
}

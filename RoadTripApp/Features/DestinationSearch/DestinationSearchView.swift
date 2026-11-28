//
//  DestinationSearchView.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/12/26.
//

import SwiftUI
import MapKit

// Search-as-you-type for a place in the trip. Hands back a Place, like the main search.
// Pass `onChooseCurrentLocation` when picking the starting point, so Current Location is offered first.
struct DestinationSearchView: View {
    var onChooseCurrentLocation: (() -> Void)?
    var onSelect: (Place) -> Void

    private let title: String
    @State private var viewModel: DestinationSearchViewModel
    @Environment(\.dismiss) private var dismiss

    init(region: MKCoordinateRegion?,
         title: String = "Destination",
         onChooseCurrentLocation: (() -> Void)? = nil,
         onSelect: @escaping (Place) -> Void) {
        self.title = title
        self.onChooseCurrentLocation = onChooseCurrentLocation
        self.onSelect = onSelect
        _viewModel = State(initialValue: DestinationSearchViewModel(region: region))
    }

    var body: some View {
        List {
            if let onChooseCurrentLocation {
                Button(action: onChooseCurrentLocation) {
                    PlaceRow(title: "Current Location", systemImage: "location.fill")
                }
            }

            if viewModel.speech.isListening {
                Label("Listening…", systemImage: "waveform")
                    .foregroundStyle(.red)
                    .symbolEffect(.variableColor.iterative)
            } else if let message = viewModel.speech.errorMessage {
                Label(message, systemImage: "mic.slash")
                    .foregroundStyle(.secondary)
            }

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
                ForEach(viewModel.choices) { place in
                    Button {
                        onSelect(place)
                    } label: {
                        PlaceRow(title: place.name, subtitle: place.address)
                    }
                }
            }
        }
        // At the top and always showing: iOS 26 otherwise shrinks it to a magnifier at the bottom on a short screen.
        .searchable(text: $viewModel.query, placement: .navigationBarDrawer(displayMode: .always), prompt: onChooseCurrentLocation == nil ? "Where to?" : "Start from…")
        .navigationTitle(title)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await viewModel.toggleListening() }
                } label: {
                    Image(systemName: viewModel.speech.isListening ? "mic.fill" : "mic")
                        .foregroundStyle(viewModel.speech.isListening ? .red : .accentColor)
                }
                .accessibilityLabel(viewModel.speech.isListening ? "Stop Listening" : "Search by Voice")
            }
        }
        .onDisappear { viewModel.speech.stop() }
    }

    private func choose(_ suggestion: MKLocalSearchCompletion) {
        Task {
            if let place = await viewModel.resolve(suggestion) {
                onSelect(place)
            }
        }
    }
}

#Preview {
    NavigationStack {
        DestinationSearchView(region: nil) { _ in }
    }
}

#Preview("Starting point") {
    NavigationStack {
        DestinationSearchView(region: nil, title: "Starting Point", onChooseCurrentLocation: {}) { _ in }
    }
}

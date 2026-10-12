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

    @State private var viewModel = DestinationSearchViewModel()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List(viewModel.suggestions, id: \.self) { suggestion in
            Button {
                Task {
                    if let item = await viewModel.resolve(suggestion) {
                        onSelect(item)
                    }
                }
            } label: {
                VStack(alignment: .leading) {
                    Text(suggestion.title)
                    Text(suggestion.subtitle)
                        .font(.caption).foregroundStyle(.secondary)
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
}

#Preview {
    NavigationStack {
        DestinationSearchView { _ in }
    }
}

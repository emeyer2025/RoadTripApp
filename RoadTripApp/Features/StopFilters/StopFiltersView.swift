//
//  StopFiltersView.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/12/26.
//

import SwiftUI

// Sheet for choosing what kinds of stops to show along the route.
struct StopFiltersView: View {
    @State private var viewModel = StopFiltersViewModel()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            Section("Show me") {
                ForEach(PlaceCategory.allCases) { category in
                    Button {
                        viewModel.toggle(category)
                    } label: {
                        HStack {
                            CategoryBadge(category: category)
                            Spacer()
                            if viewModel.selectedCategories.contains(category) {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }

            Section("Max detour") {
                Stepper("\(viewModel.maxDetourMinutes) min",
                        value: $viewModel.maxDetourMinutes, in: 1...60)
            }
        }
        .navigationTitle("Filters")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                // TODO: pass viewModel.intents back to TripMapViewModel
                Button("Done") { dismiss() }
            }
        }
    }
}

#Preview {
    NavigationStack {
        StopFiltersView()
    }
}

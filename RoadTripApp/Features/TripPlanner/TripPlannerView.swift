//
//  TripPlannerView.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/12/26.
//

import SwiftUI

// Home screen: pick where you're starting and where you're going.
struct TripPlannerView: View {
    @State private var viewModel = TripPlannerViewModel()

    var body: some View {
        Form {
            Section("From") {
                Toggle("Use my current location", isOn: $viewModel.useCurrentLocation)
                if !viewModel.useCurrentLocation {
                    TextField("Starting point", text: $viewModel.originName)
                }
            }

            Section("To") {
                Button(viewModel.destinationName) {
                    viewModel.isShowingDestinationSearch = true
                }
            }

            Section {
                Button("Start Trip") {
                    viewModel.isShowingMap = true
                }
                .disabled(!viewModel.canStartTrip)
            }
        }
        .navigationTitle("Plan a Trip")
        .navigationDestination(isPresented: $viewModel.isShowingMap) {
            TripMapView()
        }
        .sheet(isPresented: $viewModel.isShowingDestinationSearch) {
            NavigationStack {
                DestinationSearchView(onSelect: viewModel.selectDestination)
            }
        }
    }
}

#Preview {
    NavigationStack {
        TripPlannerView()
    }
}

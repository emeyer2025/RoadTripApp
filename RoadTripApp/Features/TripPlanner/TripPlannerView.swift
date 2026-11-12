//
//  TripPlannerView.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/12/26.
//

import SwiftUI
import UIKit

// The whole trip as one list: the first row is the start, the last is the final destination,
// and the rows in between are stops. No headers; the order says which is which.
struct TripPlannerView: View {
    @State private var viewModel = TripPlannerViewModel()
    @Environment(MapHomeViewModel.self) private var mapHome
    @Environment(TripSession.self) private var tripSession
    @Environment(LocationManager.self) private var locationManager
    @Environment(\.openURL) private var openURL

    var body: some View {
        @Bindable var viewModel = viewModel
        Form {
            Section {
                ForEach(Array(tripSession.items.enumerated()), id: \.element.id) { index, item in
                    row(for: item, at: index)
                        // Two items is the minimum once there's a destination, so neither offers Delete.
                        .deleteDisabled(tripSession.items.count <= 2)
                }
                .onMove(perform: tripSession.move)
                .onDelete(perform: tripSession.remove)

                Button("Add Destination", systemImage: "plus") {
                    viewModel.picker = .destination
                }
            } footer: {
                routeSummary
            }

            Section {
                Button("Start Trip") {
                    mapHome.startTrip()
                }
                .disabled(!tripSession.canStartTrip)
            } footer: {
                if let hint = viewModel.startTripHint(for: tripSession) {
                    Text(hint)
                }
            }

            if tripSession.hasTrip {
                Section {
                    Button("Clear Trip", role: .destructive, action: tripSession.clear)
                }
            }
        }
        .navigationTitle("Plan a Trip")
        .sheet(item: $viewModel.picker) { picker in
            NavigationStack {
                placePicker(picker)
            }
        }
    }

    // Tapping the first row changes the starting point. A tap gesture instead of a Button
    // keeps it looking like the rows below it.
    private func row(for item: TripItem, at index: Int) -> some View {
        LabeledContent {
            if let time = viewModel.legTimeText(to: index, in: tripSession) {
                Text(time)
            }
        } label: {
            PlaceRow(title: item.name, systemImage: viewModel.icon(for: item, at: index))
        }
        .contentShape(.rect)
        .onTapGesture {
            if index == 0 { viewModel.picker = .start }
        }
        .accessibilityAddTraits(index == 0 ? .isButton : [])
        .accessibilityHint(index == 0 ? "Changes the starting point" : "")
    }

    @ViewBuilder
    private func placePicker(_ picker: TripPlannerViewModel.PlacePicker) -> some View {
        switch picker {
        case .start:
            DestinationSearchView(region: mapHome.search.region, title: "Starting Point",
                                  onChooseCurrentLocation: {
                                      viewModel.chooseStart(.currentLocation, in: tripSession)
                                  }) { place in
                viewModel.chooseStart(.place(place), in: tripSession)
            }
        case .destination:
            DestinationSearchView(region: mapHome.search.region) { place in
                viewModel.addDestination(place, to: tripSession)
            }
        }
    }

    @ViewBuilder
    private var routeSummary: some View {
        switch viewModel.routeStatus(for: tripSession,
                                     hasLocation: locationManager.currentLocation != nil,
                                     isLocationDenied: locationManager.isDenied) {
        case .hidden:
            EmptyView()
        case .failed(let message):
            VStack(alignment: .leading, spacing: 4) {
                Text(message).foregroundStyle(.red)
                Button("Try Again", action: tripSession.retryRoute)
            }
        case .ready(let summary):
            Text(summary)
        case .locationDenied:
            VStack(alignment: .leading, spacing: 4) {
                Text("Location access is off, so the route has no starting point.")
                Button("Open Settings", action: openSettings)
            }
        case .waitingForLocation:
            Text("Waiting for your location…")
        case .calculating:
            HStack {
                ProgressView()
                Text("Calculating route…")
            }
        }
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            openURL(url)
        }
    }
}

#Preview {
    NavigationStack {
        TripPlannerView()
    }
    .previewEnvironment()
}

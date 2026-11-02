//
//  TripPlannerView.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/12/26.
//

import SwiftUI
import UIKit

struct TripPlannerView: View {
    @State private var viewModel = TripPlannerViewModel()
    @Environment(MapHomeViewModel.self) private var mapHome
    @Environment(TripSession.self) private var tripSession
    @Environment(LocationManager.self) private var locationManager
    @Environment(\.openURL) private var openURL

    var body: some View {
        Form {
            Section("From") {
                Label("Current Location", systemImage: "location.fill")
            }

            Section {
                ForEach(tripSession.waypoints) { waypoint in
                    LabeledContent {
                        if let time = viewModel.legTimeText(to: waypoint, in: tripSession) {
                            Text(time)
                        }
                    } label: {
                        PlaceRow(title: waypoint.name, systemImage: "mappin.circle.fill")
                    }
                }
                .onMove(perform: tripSession.move)
                .onDelete(perform: tripSession.remove)

                Button("Add Destination", systemImage: "plus") {
                    viewModel.isShowingDestinationSearch = true
                }
            } header: {
                Text("Destinations")
            } footer: {
                routeSummary
            }

            if !tripSession.stops.isEmpty {
                Section("Stops") {
                    ForEach(tripSession.stops) { stop in
                        PlaceRow(title: stop.name, subtitle: stop.address, systemImage: stop.icon)
                    }
                    .onDelete(perform: tripSession.removeStops)
                }
            }

            Section {
                Button("Start Trip") {
                    mapHome.startTrip()
                }
                .disabled(!tripSession.canStartTrip)

                Button {
                    viewModel.beginSaving(tripSession)
                } label: {
                    HStack {
                        Label(viewModel.isSaving ? "Saving…" : "Save Trip", systemImage: "bookmark")
                        Spacer()
                        if viewModel.isSaving {
                            ProgressView()
                        }
                    }
                }
                .disabled(!tripSession.canStartTrip || viewModel.isSaving)
            } footer: {
                if let message = viewModel.saveMessage {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(message)
                            .foregroundStyle(viewModel.saveFailed ? .red : .secondary)
                        if viewModel.saveFailed {
                            Button("Try Again") {
                                Task { await viewModel.saveTrip(from: tripSession) }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Plan a Trip")
        .alert("Save Trip", isPresented: $viewModel.isShowingSaveTrip) {
            TextField("Trip name", text: $viewModel.tripName)
            Button("Save") {
                Task { await viewModel.saveTrip(from: tripSession) }
            }
            .disabled(viewModel.tripName.trimmingCharacters(in: .whitespaces).isEmpty)
            Button("Cancel", role: .cancel) {}
        }
        .sheet(isPresented: $viewModel.isShowingDestinationSearch) {
            NavigationStack {
                DestinationSearchView(region: mapHome.search.region) { item in
                    viewModel.addDestination(item, to: tripSession)
                }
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

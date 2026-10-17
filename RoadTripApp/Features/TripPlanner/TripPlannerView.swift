//
//  TripPlannerView.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/12/26.
//

import SwiftUI

// Home screen: where you're starting and the places you're heading to, in order.
struct TripPlannerView: View {
    @State private var viewModel = TripPlannerViewModel()
    @Environment(TripSession.self) private var tripSession
    @Environment(LocationManager.self) private var locationManager

    var body: some View {
        Form {
            Section("From") {
                Toggle("Use my current location", isOn: $viewModel.useCurrentLocation)
                if !viewModel.useCurrentLocation {
                    TextField("Starting point", text: $viewModel.originName)
                }
            }

            Section {
                ForEach(tripSession.waypoints) { waypoint in
                    LabeledContent {
                        if let time = viewModel.legTimeText(to: waypoint, in: tripSession) {
                            Text(time)
                        }
                    } label: {
                        Label(waypoint.name, systemImage: "mappin.circle.fill")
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

            Section {
                Button("Start Trip") {
                    viewModel.isShowingMap = true
                }
                .disabled(!tripSession.canStartTrip)
            }
        }
        .navigationTitle("Plan a Trip")
        .onChange(of: viewModel.useCurrentLocation, initial: true) { _, useCurrent in
            if useCurrent {
                locationManager.requestPermission()
            }
        }
        .navigationDestination(isPresented: $viewModel.isShowingMap) {
            TripMapView()
        }
        .sheet(isPresented: $viewModel.isShowingDestinationSearch) {
            NavigationStack {
                DestinationSearchView { item in
                    viewModel.addDestination(item, to: tripSession)
                }
            }
        }
    }

    @ViewBuilder
    private var routeSummary: some View {
        switch viewModel.routeStatus(for: tripSession, hasLocation: locationManager.currentLocation != nil) {
        case .hidden:
            EmptyView()
        case .failed(let message):
            Text(message).foregroundStyle(.red)
        case .ready(let summary):
            Text(summary)
        case .waitingForLocation:
            Text("Waiting for your location…")
        case .calculating:
            HStack {
                ProgressView()
                Text("Calculating route…")
            }
        }
    }
}

#Preview {
    let locationManager = LocationManager()
    NavigationStack {
        TripPlannerView()
    }
    .environment(locationManager)
    .environment(TripSession(locationManager: locationManager))
}

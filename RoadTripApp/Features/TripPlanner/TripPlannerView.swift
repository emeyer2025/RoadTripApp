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

            Section {
                Button("Start Trip") {
                    viewModel.isShowingMap = true
                }
                .disabled(!tripSession.canStartTrip)
            }
        }
        .navigationTitle("Plan a Trip")
        .onAppear {
            locationManager.requestPermission()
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
        switch viewModel.routeStatus(for: tripSession,
                                     hasLocation: locationManager.currentLocation != nil,
                                     isLocationDenied: locationManager.isDenied) {
        case .hidden:
            EmptyView()
        case .failed(let message):
            Text(message).foregroundStyle(.red)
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
    let locationManager = LocationManager()
    NavigationStack {
        TripPlannerView()
    }
    .environment(locationManager)
    .environment(TripSession(locationManager: locationManager))
}

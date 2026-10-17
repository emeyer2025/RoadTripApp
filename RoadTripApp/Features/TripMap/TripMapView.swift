//
//  TripMapView.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/2/26.
//

import SwiftUI
import MapKit

struct TripMapView: View {
    @State private var viewModel = TripMapViewModel()
    @State private var cameraPosition: MapCameraPosition = .automatic
    @Environment(TripSession.self) private var tripSession

    var body: some View {
        Map(position: $cameraPosition, selection: $viewModel.selectedID) {
            UserAnnotation()

            ForEach(tripSession.legs, id: \.self) { leg in
                MapPolyline(leg)
                    .stroke(.blue, lineWidth: 5)
            }

            ForEach(tripSession.waypoints) { waypoint in
                Marker(item: waypoint.mapItem)
            }

            ForEach(viewModel.stops) { stop in
                Marker(stop.name, systemImage: stop.category.icon, coordinate: stop.coordinate)
                    .tint(stop.category.color)
                    .tag(stop.id)
            }
        }
        // Zoom out to show the whole trip whenever the route changes.
        .onChange(of: tripSession.legs, initial: true) { _, legs in
            let rect = legs.map(\.polyline.boundingMapRect).reduce(MKMapRect.null) { $0.union($1) }
            if !rect.isNull {
                cameraPosition = .rect(rect)
            }
        }
        .safeAreaInset(edge: .top) {
            if let message = tripSession.routeErrorMessage {
                Text(message)
                    .font(.subheadline)
                    .padding(8)
                    .background(.regularMaterial, in: .capsule)
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let stop = viewModel.selectedStop {
                Button {
                    viewModel.isShowingStopDetail = true
                } label: {
                    StopCard(stop: stop)
                }
                .buttonStyle(.plain)
                .background(.regularMaterial, in: .rect(cornerRadius: 16))
                .padding()
            }
        }
        .toolbar {
            Button("Filters", systemImage: "line.3.horizontal.decrease.circle") {
                viewModel.isShowingFilters = true
            }
        }
        .navigationDestination(isPresented: $viewModel.isShowingStopDetail) {
            if let stop = viewModel.selectedStop {
                StopDetailView(stop: stop)
            }
        }
        .sheet(isPresented: $viewModel.isShowingFilters) {
            NavigationStack {
                StopFiltersView()
            }
        }
    }
}

#Preview {
    let locationManager = LocationManager()
    NavigationStack {
        TripMapView()
    }
    .environment(locationManager)
    .environment(TripSession(locationManager: locationManager))
}

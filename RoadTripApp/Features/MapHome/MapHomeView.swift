//
//  MapHomeView.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/23/26.
//

import SwiftUI
import MapKit

// Root screen: a full-screen map with a bottom sheet that never goes away, like Apple Maps.
struct MapHomeView: View {
    @Environment(MapHomeViewModel.self) private var model
    @Environment(TripSession.self) private var tripSession
    @Environment(LocationManager.self) private var locationManager

    var body: some View {
        @Bindable var model = model
        Map(position: $model.cameraPosition, selection: $model.mapSelection) {
            UserAnnotation()

            ForEach(tripSession.legs, id: \.self) { leg in
                MapPolyline(leg)
                    .stroke(.blue, lineWidth: 5)
            }

            ForEach(tripSession.waypoints) { waypoint in
                Marker(item: waypoint.mapItem)
            }

            ForEach(model.search.results) { recommendation in
                let place = recommendation.place
                Marker(place.name, systemImage: place.icon, coordinate: place.coordinate)
                    .tint(place.color)
                    .tag(place.id)
            }
        }
        .mapControls {
            MapUserLocationButton()
            MapCompass()
        }
        .onMapCameraChange(frequency: .onEnd) { context in
            model.search.region = context.region
        }
        .onChange(of: tripSession.legs, initial: true) { _, legs in
            model.frameRoute(legs)
        }
        .safeAreaInset(edge: .top) {
            if let message = tripSession.routeErrorMessage {
                Text(message)
                    .font(.subheadline)
                    .padding(8)
                    .cardBackground(in: .capsule)
            }
        }
        .sheet(isPresented: .constant(true)) {
            sheetContent
                .presentationDetents([.peek, .medium, .large], selection: $model.detent)
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
                .interactiveDismissDisabled()
        }
        .onAppear {
            locationManager.requestPermission()
        }
    }

    // Other sheets must be presented from in here; the map can't present while this sheet is up.
    private var sheetContent: some View {
        @Bindable var model = model
        return NavigationStack(path: $model.path) {
            SearchHomeView()
                .navigationDestination(for: MapHomeViewModel.Route.self) { route in
                    switch route {
                    case .results:
                        SearchResultsView()
                    case .place(let id):
                        if let recommendation = model.recommendation(for: id) {
                            PlaceDetailView(recommendation: recommendation)
                        }
                    case .tripPlanner:
                        TripPlannerView()
                    }
                }
        }
    }
}

#Preview {
    let locationManager = LocationManager()
    MapHomeView()
        .environment(locationManager)
        .environment(TripSession(locationManager: locationManager))
        .environment(MapHomeViewModel())
}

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
    @Environment(SavedPlacesStore.self) private var savedPlaces
    @Environment(FeedbackStore.self) private var feedback
    @State private var mapHeight: CGFloat = 0

    var body: some View {
        @Bindable var model = model
        Map(position: $model.cameraPosition, selection: $model.mapSelection) {
            UserAnnotation()

            ForEach(tripSession.legs, id: \.self) { leg in
                MapPolyline(leg)
                    .stroke(.blue, lineWidth: 5)
            }

            ForEach(Array(tripSession.items.enumerated()), id: \.element.id) { index, item in
                if let place = item.place {
                    if index == 0 {
                        // The blue dot only ever means Current Location, so a chosen start gets its own marker.
                        Annotation(place.name, coordinate: place.coordinate) {
                            StartMarker()
                        }
                        .tag(place.id)
                    } else {
                        Marker(item: place.mapItem)
                            .tag(place.id)
                    }
                }
            }

            ForEach(model.search.results) { recommendation in
                let place = recommendation.place
                Marker(place.name, systemImage: place.icon, coordinate: place.coordinate)
                    .tint(place.color)
                    .tag(place.id)
            }

            ForEach(model.savedPlacesOnMap) { saved in
                let place = saved.place
                Marker(place.name, systemImage: saved.isPinned ? "pin.fill" : place.icon, coordinate: place.coordinate)
                    .tint(place.color)
                    .tag(place.id)
            }
        }
        .mapControls {
            // With location access off it can't find you, and it spun forever.
            if !locationManager.isDenied {
                MapUserLocationButton()
            }
            MapCompass()
        }
        // The map frames pins and routes inside its safe area, so this keeps them above the sheet.
        .safeAreaPadding(.bottom, sheetHeight)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { mapHeight = $0 }
        .onMapCameraChange(frequency: .onEnd) { context in
            model.search.region = context.region
        }
        .onChange(of: tripSession.legs, initial: true) { _, legs in
            model.frameRoute(legs)
        }
        .onChange(of: locationManager.isDenied) {
            model.showHomeIfLocationDenied()
        }
        .safeAreaInset(edge: .top) {
            if let message = tripSession.routeErrorMessage {
                HStack {
                    Text(message)
                    Button("Retry", action: tripSession.retryRoute)
                }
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
        .task {
            await savedPlaces.load()
            model.showHomeIfLocationDenied()   // the saved places are what it frames
        }
        // Its own task, so visits and saved places load at the same time.
        .task {
            await feedback.load()
        }
    }

    // Roughly how much of the map the sheet covers. At full height the map is hidden anyway.
    private var sheetHeight: CGFloat {
        model.detent == .peek ? MapHomeViewModel.peekHeight : mapHeight / 2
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
                    case .place(let place):
                        PlaceDetailView(recommendation: model.recommendation(for: place),
                                        mustHaves: model.mustHaves(for: place))
                    case .tripPlanner:
                        TripPlannerView()
                    }
                }
        }
    }
}

// Where a trip starts when it isn't Current Location: a hollow circle, like Apple Maps.
private struct StartMarker: View {
    var body: some View {
        Circle()
            .fill(.white)
            .stroke(Color(.darkGray), lineWidth: 4)
            .frame(width: 18, height: 18)
            .shadow(radius: 2)
    }
}

#Preview {
    MapHomeView()
        .previewEnvironment()
}

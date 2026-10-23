//
//  RoadTripAppApp.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 9/30/26.
//

import SwiftUI
import SwiftData

@main
struct RoadTripAppApp: App {
    // Shared app-wide through the environment.
    @State private var locationManager: LocationManager
    @State private var tripSession: TripSession
    @State private var mapHome = MapHomeViewModel()

    init() {
        let locationManager = LocationManager()
        _locationManager = State(initialValue: locationManager)
        _tripSession = State(initialValue: TripSession(locationManager: locationManager))
    }

    var body: some Scene {
        WindowGroup {
            MapHomeView()
                .environment(locationManager)
                .environment(tripSession)
                .environment(mapHome)
        }
    }
}

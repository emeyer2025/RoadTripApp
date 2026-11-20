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
    @State private var settings: SettingsStore
    @State private var savedPlaces: SavedPlacesStore
    @State private var feedback: FeedbackStore
    @State private var mapHome: MapHomeViewModel

    // Each one is handed what it depends on, in order.
    init() {
        let locationManager = LocationManager()
        let tripSession = TripSession(locationManager: locationManager)
        let settings = SettingsStore()
        let savedPlaces = SavedPlacesStore()
        let feedback = FeedbackStore()
        _locationManager = State(initialValue: locationManager)
        _tripSession = State(initialValue: tripSession)
        _settings = State(initialValue: settings)
        _savedPlaces = State(initialValue: savedPlaces)
        _feedback = State(initialValue: feedback)
        _mapHome = State(initialValue: MapHomeViewModel(tripSession: tripSession,
                                                        locationManager: locationManager,
                                                        settings: settings,
                                                        savedPlaces: savedPlaces,
                                                        feedback: feedback))
    }

    var body: some Scene {
        WindowGroup {
            MapHomeView()
                .environment(locationManager)
                .environment(tripSession)
                .environment(settings)
                .environment(savedPlaces)
                .environment(feedback)
                .environment(mapHome)
                .task {
                    await settings.load()
                }
                .onChange(of: settings.settings.avoidTolls, initial: true) { _, avoidTolls in
                    tripSession.avoidTolls = avoidTolls
                }
        }
    }
}

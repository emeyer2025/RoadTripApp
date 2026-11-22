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
    @State private var connection = ConnectionMonitor()

    @Environment(\.scenePhase) private var scenePhase

    // Set when onboarding's Continue is done, so later launches open straight to the map.
    @AppStorage("hasSeenOnboarding") private var hasSeenOnboarding = false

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
            // Onboarding replaces the map instead of covering it: the map's own sheet never closes,
            // so nothing else can be presented over it from here.
            Group {
                if hasSeenOnboarding {
                    MapHomeView()
                } else {
                    OnboardingView {
                        withAnimation { hasSeenOnboarding = true }
                    }
                }
            }
            .environment(locationManager)
            .environment(tripSession)
            .environment(settings)
            .environment(savedPlaces)
            .environment(feedback)
            .environment(mapHome)
            // Settings start loading during onboarding, so the map has them when it appears.
            .task {
                await settings.load()
            }
            .onChange(of: settings.settings.avoidTolls, initial: true) { _, avoidTolls in
                tripSession.avoidTolls = avoidTolls
            }
            // Changes made in a dead zone sync as soon as signal returns, or when the app reopens,
            // since iOS pauses the app in the background and it can miss the moment signal came back.
            .onChange(of: connection.isOnline) { _, isOnline in
                if isOnline { syncWaitingChanges() }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { syncWaitingChanges() }
            }
        }
    }

    // Each store on its own, so a slow one doesn't hold up the others. Each does nothing
    // unless it has an unsent change or its last load failed.
    private func syncWaitingChanges() {
        Task { await settings.retryIfNeeded() }
        Task { await savedPlaces.retryIfNeeded() }
        Task { await feedback.retryIfNeeded() }
    }
}

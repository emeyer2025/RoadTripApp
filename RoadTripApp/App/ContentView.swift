//
//  ContentView.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 9/30/26.
//
import SwiftUI

// Root of the app. Each tab owns its own NavigationStack.
struct ContentView: View {
    var body: some View {
        TabView {
            Tab("Plan", systemImage: "car.fill") {
                NavigationStack {
                    TripPlannerView()
                }
            }

            Tab("Saved", systemImage: "bookmark.fill") {
                NavigationStack {
                    SavedTripsView()
                }
            }

            Tab("Settings", systemImage: "gearshape.fill") {
                NavigationStack {
                    SettingsView()
                }
            }
        }
    }
}


#Preview{
    let locationManager = LocationManager()
    ContentView()
        .environment(locationManager)
        .environment(TripSession(locationManager: locationManager))
}

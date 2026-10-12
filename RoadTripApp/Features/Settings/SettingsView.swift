//
//  SettingsView.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/12/26.
//

import SwiftUI

// App-wide preferences.
struct SettingsView: View {
    @State private var viewModel = SettingsViewModel()

    var body: some View {
        Form {
            Section("Stops") {
                Stepper("Default max detour: \(viewModel.defaultMaxDetourMinutes) min",
                        value: $viewModel.defaultMaxDetourMinutes, in: 1...60)
                Toggle("Show gas prices", isOn: $viewModel.showGasPrices)
            }

            Section("Route") {
                Toggle("Avoid tolls", isOn: $viewModel.avoidTolls)
            }
        }
        .navigationTitle("Settings")
    }
}

#Preview {
    NavigationStack {
        SettingsView()
    }
}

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
                Stepper("Default max detour: \(viewModel.settings.defaultMaxDetourMinutes) min",
                        value: $viewModel.settings.defaultMaxDetourMinutes, in: 1...60)
                Toggle("Show gas prices", isOn: $viewModel.settings.showGasPrices)
            }

            Section {
                Toggle("Avoid tolls", isOn: $viewModel.settings.avoidTolls)
            } header: {
                Text("Route")
            } footer: {
                if let message = viewModel.errorMessage {
                    Text(message).foregroundStyle(.red)
                }
            }
        }
        .disabled(!viewModel.isLoaded)
        .navigationTitle("Settings")
        .task {
            await viewModel.load()
        }
        .onChange(of: viewModel.settings) {
            viewModel.scheduleSave()
        }
    }
}

#Preview {
    NavigationStack {
        SettingsView()
    }
}

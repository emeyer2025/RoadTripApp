//
//  SettingsView.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/12/26.
//

import SwiftUI

// App-wide preferences.
struct SettingsView: View {
    @Environment(SettingsStore.self) private var store
    @Environment(FeedbackStore.self) private var feedback

    var body: some View {
        @Bindable var store = store
        Form {
            if let message = store.errorMessage, store.isReady {
                RetryRow(message: message) {
                    Task { await store.load() }
                }
            }

            // Visits tune ranked searches the way Favorites and Avoid do, so they're kept with them
            // here instead of on Search Home. Tapping a place closes Settings and shows it on the map.
            Section {
                NavigationLink {
                    VisitedPlacesView()
                } label: {
                    LabeledContent {
                        if !feedback.newestFirst.isEmpty {
                            Text("\(feedback.newestFirst.count)")
                        }
                    } label: {
                        Label("Visited Places", systemImage: "checkmark.circle")
                    }
                }
            } footer: {
                Text("👍 moves a place up in chips and asks. 👎 hides it.")
            }

            Section("Stops") {
                Stepper("Default max detour: \(store.settings.defaultMaxDetourMinutes) min",
                        value: $store.settings.defaultMaxDetourMinutes, in: 1...60)
            }

            Section("Route") {
                Toggle("Avoid tolls", isOn: $store.settings.avoidTolls)
            }
        }
        .disabled(!store.isReady)
        .overlay {
            if !store.isReady {
                if let message = store.errorMessage {
                    RetryStateView(title: "Couldn't Load Settings", message: message) {
                        Task { await store.load() }
                    }
                    .background(.background)
                } else {
                    ProgressView("Loading settings…")
                }
            }
        }
        .navigationTitle("Settings")
        .task {
            await store.load()
        }
        .onChange(of: store.settings) {
            store.scheduleSave()
        }
    }
}

#Preview {
    NavigationStack {
        SettingsView()
    }
    .previewEnvironment()
}

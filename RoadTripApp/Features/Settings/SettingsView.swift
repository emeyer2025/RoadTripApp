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
                Text("Liked places move up in chips and asks. Disliked places move down.")
            }

            SettingsWordListSection(title: "Favorites", otherTitle: "Avoid",
                                    words: store.settings.favorites,
                                    explanation: "Favorites rank matching places higher in chips and asks. Typed searches don't use them.",
                                    add: store.addFavorite, remove: store.remove)

            SettingsWordListSection(title: "Avoid", otherTitle: "Favorites",
                                    words: store.settings.avoid,
                                    explanation: "Avoid hides matching places from chips and asks. Typed searches don't use it.",
                                    add: store.addAvoid, remove: store.remove)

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

// Each list keeps its own draft and result while SettingsStore owns validation and saving.
private struct SettingsWordListSection: View {
    let title: String
    let otherTitle: String
    let words: [String]
    let explanation: String
    let add: (String) -> WordListResult
    let remove: (String) -> Void

    @State private var draft = ""
    @State private var result: WordListResult?

    var body: some View {
        Section {
            ForEach(words, id: \.self) { word in
                Text(word)
            }
            .onDelete { offsets in
                for index in offsets { remove(words[index]) }
                result = nil
            }

            HStack {
                TextField("Word or name", text: Binding(
                    get: { draft },
                    set: { draft = $0; result = nil }))
                    .accessibilityLabel("New word for \(title)")
                    .autocorrectionDisabled()   // so names like Chick-fil-A aren't "fixed"
                    .submitLabel(.done)
                    .onSubmit(addWord)
                Button("Add", action: addWord)
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Add to \(title)")
            }

            if let message {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(isRejected ? Color.red : Color.secondary)
            }
        } header: {
            Text("\(title) (\(words.count) of \(UserSettings.maxWords))")
        } footer: {
            Text(explanation)
        }
    }

    private var message: String? {
        switch result {
        case .moved: "Moved from \(otherTitle)"
        case .alreadyThere: "Already in \(title)"
        case .rejected(let problem): problem.message
        case .added, nil: nil
        }
    }

    private var isRejected: Bool {
        if case .rejected = result { true } else { false }
    }

    private func addWord() {
        let outcome = add(draft)
        if outcome == .added || outcome == .moved { draft = "" }
        result = outcome
    }
}

#if DEBUG
private struct SettingsPreviewBackend: SettingsBackend {
    var settings: UserSettings

    func load() async throws -> UserSettings { settings }
    func save(_ settings: UserSettings) async throws {}
}

// The preview store goes inside .previewEnvironment(), because the environment value
// closest to the view wins; outside, the default store would replace it.
#Preview("Favorites and Avoid") {
    NavigationStack {
        SettingsView()
    }
    .environment(SettingsStore(
        repository: SettingsPreviewBackend(settings: UserSettings(favorites: ["BBQ", "Chick-fil-A"], avoid: ["Sushi"])),
        defaults: UserDefaults(suiteName: "SettingsPreview-\(UUID())")!))
    .previewEnvironment()
}

#Preview("Empty word lists") {
    NavigationStack {
        SettingsView()
    }
    .environment(SettingsStore(
        repository: SettingsPreviewBackend(settings: UserSettings()),
        defaults: UserDefaults(suiteName: "SettingsPreview-\(UUID())")!))
    .previewEnvironment()
}
#endif

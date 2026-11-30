//
//  SearchHomeView.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/23/26.
//

import SwiftUI

// The sheet's first screen: search bar, category chips, trip planning, sample asks, and saved places.
// While you type, an Ask row and suggestions replace everything below the search bar.
struct SearchHomeView: View {
    @Environment(MapHomeViewModel.self) private var model
    @Environment(SavedPlacesStore.self) private var savedPlaces
    @Environment(FeedbackStore.self) private var feedback
    @Environment(TripSession.self) private var tripSession
    @Environment(\.openURL) private var openURL
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        @Bindable var model = model
        return List {
            if model.search.query.isEmpty {
                // First, so the lowest sheet height shows it: the route on the map needs a name.
                currentTrip
                chips
                resumeTrip

                // With a trip, the Your Trip card opens the planner instead.
                if !tripSession.hasTrip {
                    Section {
                        Button("Plan a Trip", systemImage: "car.fill", action: model.openPlanner)
                    }
                }

                if model.canAsk {
                    Section("Try asking") {
                        ForEach(MapHomeViewModel.sampleAsks, id: \.self) { ask in
                            Button { model.ask(ask) } label: { AskRow(title: ask) }
                        }
                    }
                }

                SavedPlacesSection()
            } else {
                // From 2 words. Return asks too once it's a sentence (3+ words); shorter is a plain search.
                if let ask = model.askableQuery {
                    Button { model.ask(ask) } label: {
                        AskRow(title: "Ask “\(ask)”", subtitle: "Uses your preferences")
                    }
                }
                if model.showsSuggestions {
                    if model.search.suggestionsDidFail {
                        Label("Suggestions aren't available right now. Press Search to try anyway.",
                              systemImage: "exclamationmark.triangle")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(model.search.suggestions, id: \.self) { suggestion in
                        Button {
                            model.select(suggestion)
                        } label: {
                            PlaceRow(title: suggestion.title, subtitle: suggestion.subtitle)
                        }
                    }
                }
            }
        }
        .listSectionSpacing(.compact)
        .contentMargins(.top, 0, for: .scrollContent)
        .safeAreaInset(edge: .top) {
            searchBar
        }
        .toolbar(.hidden, for: .navigationBar)
        // Each time you come back here, tries saved places and visits again if the last load or change failed.
        .task(id: model.path.isEmpty) {
            if model.path.isEmpty {
                await savedPlaces.retryIfNeeded()
                await feedback.retryIfNeeded()
            }
        }
        .onChange(of: isSearchFocused) { _, focused in
            if focused { model.searchFieldFocused() }
        }
        .sheet(isPresented: $model.isShowingSettings) {
            NavigationStack {
                SettingsView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { model.isShowingSettings = false }
                        }
                    }
            }
        }
    }

    private var chips: some View {
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(PlaceCategory.allCases) { category in
                        Button {
                            model.searchCategory(category)
                        } label: {
                            CategoryBadge(category: category)
                        }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                    }
                }
                .padding(.horizontal)
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        } footer: {
            // Chips search along the route when there is one, so the results change; this says why.
            if tripSession.isRouteCurrent {
                Text("Searching along your route")
            }
        }
    }

    // The trip on the map, so its route line has a name and a way back to the planner.
    @ViewBuilder
    private var currentTrip: some View {
        if tripSession.hasTrip, let destination = tripSession.items.last {
            Section {
                HStack(spacing: 12) {
                    Button(action: model.openPlanner) {
                        PlaceRow(title: "Your Trip to \(destination.name)",
                                 subtitle: model.tripSummary, systemImage: "car.fill")
                    }
                    Spacer()
                    Button("End", role: .destructive, action: model.endTrip)
                        .accessibilityLabel("End Trip")
                    // Last, where the thumb lands. Green like Apple Maps' Go, and apart from the red End.
                    if model.offersGo {
                        Button("Go") {
                            if let url = model.startTrip() {
                                openURL(url)
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .buttonBorderShape(.capsule)
                        .tint(.green)
                        .disabled(!tripSession.canStartTrip)
                        .accessibilityLabel("Start Trip")
                    }
                }
                .buttonStyle(.borderless)   // several buttons in one row, each tapped on its own
            }
        }
    }

    // The trip from before the app closed, offered instead of loaded, like Apple Maps.
    @ViewBuilder
    private var resumeTrip: some View {
        let items = tripSession.resumableItems
        if let start = items.first, let destination = items.last, items.count >= 2 {
            Section {
                HStack {
                    Button(action: model.resumeTrip) {
                        PlaceRow(title: "Resume Trip to \(destination.name)",
                                 subtitle: resumeSubtitle(from: start, via: items.dropFirst().dropLast().map(\.name)),
                                 systemImage: "car.fill")
                    }
                    Spacer()
                    Button("Dismiss", systemImage: "xmark.circle.fill") {
                        tripSession.dismissResumableTrip()
                    }
                    .labelStyle(.iconOnly)
                    .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)   // two buttons in one row, each tapped on its own
            }
        }
    }

    // "Via Raleigh, Sheetz" from where you are; "From Home via Raleigh" from somewhere else.
    private func resumeSubtitle(from start: TripItem, via stops: [String]) -> String {
        let via = stops.joined(separator: ", ")
        if start.isCurrentLocation {
            return stops.isEmpty ? "From My Location" : "Via " + via
        }
        return stops.isEmpty ? "From \(start.name)" : "From \(start.name) via \(via)"
    }

    private var searchBar: some View {
        @Bindable var search = model.search
        return HStack {
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField(model.canAsk ? "Search or ask" : "Search Maps", text: $search.query)
                    .focused($isSearchFocused)
                    .submitLabel(.search)
                    .onSubmit(model.submitQuery)
            }
            .padding(10)
            .background(.quaternary, in: .rect(cornerRadius: 10))

            Button("Profile", systemImage: "person.crop.circle.fill", action: model.openSettings)
            .labelStyle(.iconOnly)
            .font(.title)

            Image(.roadTripMark)
                .resizable()
                .scaledToFit()
                .frame(width: 28, height: 28)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .padding()
        .background(Color(.systemGroupedBackground))
    }
}

#Preview {
    NavigationStack {
        SearchHomeView()
    }
    .previewEnvironment()
}

#Preview("Ask on") {
    NavigationStack {
        SearchHomeView()
    }
    .previewEnvironment { $0.canAsk = true }
}

#Preview("With a trip") {
    NavigationStack {
        SearchHomeView()
    }
    .previewEnvironment { model in
        model.planTrip(to: Recommendation.samples[0].place)
        model.path = []
    }
}

#Preview("Typing an ask") {
    NavigationStack {
        SearchHomeView()
    }
    .previewEnvironment { model in
        model.canAsk = true
        model.search.query = "fun dinner for a group"
    }
}

//
//  SearchHomeView.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/23/26.
//

import SwiftUI

// The sheet's first screen: search bar, category chips, trip planning, and saved places.
// While you type, suggestions replace everything below the search bar.
struct SearchHomeView: View {
    @Environment(MapHomeViewModel.self) private var model
    @Environment(SavedPlacesStore.self) private var savedPlaces
    @Environment(TripSession.self) private var tripSession
    @State private var isShowingSettings = false
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        List {
            if model.search.query.isEmpty {
                chips
                resumeTrip

                Section {
                    Button("Plan a Trip", systemImage: "car.fill") {
                        model.path.append(.tripPlanner)
                    }
                }

                SavedPlacesSection()
            } else {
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
        .listSectionSpacing(.compact)
        .contentMargins(.top, 0, for: .scrollContent)
        .safeAreaInset(edge: .top) {
            searchBar
        }
        .toolbar(.hidden, for: .navigationBar)
        // Each time you come back here, tries saved places again if the last load or save failed.
        .task(id: model.path.isEmpty) {
            if model.path.isEmpty {
                await savedPlaces.retryIfNeeded()
            }
        }
        .onChange(of: isSearchFocused) { _, focused in
            if focused { model.detent = .large }
        }
        .sheet(isPresented: $isShowingSettings) {
            NavigationStack {
                SettingsView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { isShowingSettings = false }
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
        }
    }

    // The trip from before the app closed, offered instead of loaded, like Apple Maps.
    @ViewBuilder
    private var resumeTrip: some View {
        let items = tripSession.resumableItems
        if let start = items.first, let destination = items.last, items.count >= 2 {
            Section {
                HStack {
                    Button {
                        tripSession.resumeTrip()
                        model.path.append(.tripPlanner)
                    } label: {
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
                TextField("Search Maps", text: $search.query)
                    .focused($isSearchFocused)
                    .submitLabel(.search)
                    .onSubmit(model.submitQuery)
            }
            .padding(10)
            .background(.quaternary, in: .rect(cornerRadius: 10))

            Button("Profile", systemImage: "person.crop.circle.fill") {
                isShowingSettings = true
            }
            .labelStyle(.iconOnly)
            .font(.title)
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

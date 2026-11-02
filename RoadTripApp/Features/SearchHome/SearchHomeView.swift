//
//  SearchHomeView.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/23/26.
//

import SwiftUI

// The sheet's first screen: search bar, category chips, trip planning, and saved trips.
// While you type, suggestions replace everything below the search bar.
struct SearchHomeView: View {
    @Environment(MapHomeViewModel.self) private var model
    @State private var savedTrips = SavedTripsViewModel()
    @State private var isShowingSettings = false
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        List {
            if model.search.query.isEmpty {
                chips

                Section {
                    Button("Plan a Trip", systemImage: "car.fill") {
                        model.path.append(.tripPlanner)
                    }
                }

                SavedTripsSection(viewModel: savedTrips, onOpen: model.open)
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
        // Refreshes on launch and each time you come back here, e.g. after saving a trip.
        .task(id: model.path.isEmpty) {
            if model.path.isEmpty {
                await savedTrips.load()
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

//
//  SearchHomeView.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/23/26.
//

import SwiftUI

// The sheet's first screen: search bar, category chips, trip planning, and saved trips.
struct SearchHomeView: View {
    @Environment(MapHomeViewModel.self) private var model
    @State private var isShowingSettings = false
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        List {
            Section {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(PlaceCategory.allCases) { category in
                            Button {
                                model.search(category)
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

            Section {
                Button("Plan a Trip", systemImage: "car.fill") {
                    model.path.append(.tripPlanner)
                }
            }

            SavedTripsSection()
        }
        .listSectionSpacing(.compact)
        .contentMargins(.top, 0, for: .scrollContent)
        .safeAreaInset(edge: .top) {
            searchBar
        }
        .toolbar(.hidden, for: .navigationBar)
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

    private var searchBar: some View {
        @Bindable var model = model
        return HStack {
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search Maps", text: $model.query)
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
    .environment(MapHomeViewModel())
}

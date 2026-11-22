//
//  SearchResultsView.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/23/26.
//

import SwiftUI

// Results for a search, a category chip, or an ask. Each row opens that place's detail.
// An ask shows what it understood; a long typed search offers to run as an ask.
// Long searches fill in as they go: status on top, stops as they're found, skeletons until the first one.
struct SearchResultsView: View {
    @Environment(MapHomeViewModel.self) private var model

    var body: some View {
        List {
            if model.canAskInstead || model.search.summary != nil {
                Section {
                    if model.canAskInstead {
                        Button(action: model.askInstead) {
                            AskRow(title: "Ask instead", subtitle: "Uses your preferences")
                        }
                    }
                    if let summary = model.search.summary {
                        Label(summary, systemImage: "sparkles")
                            .font(.subheadline)
                            .foregroundStyle(Color.ai)
                            .listRowBackground(Color.clear)   // reads as a subtitle, not a row
                    }
                }
            }

            Section {
                if case .loading(let status, let found) = model.search.phase {
                    LoadingStatusRow(text: status, isSlow: model.search.isSlow)
                    if found.isEmpty {
                        ForEach(0..<4, id: \.self) { _ in
                            RecommendationSkeleton()
                        }
                    }
                }

                ForEach(model.search.results) { recommendation in
                    NavigationLink(value: MapHomeViewModel.Route.place(recommendation.place)) {
                        RecommendationCard(recommendation: recommendation, mustHaves: model.search.mustHaves)
                    }
                }

                // In the list, not over it, so it sits under the summary and "Ask instead".
                if case .loaded(let found) = model.search.phase, found.isEmpty {
                    noResults
                        .listRowBackground(Color.clear)
                }
            } footer: {
                if model.search.results.contains(where: { $0.facts != nil }) {
                    FoursquareAttribution()
                }
            }
        }
        .animation(.default, value: model.search.results.map(\.id))
        .overlay {
            if case .failed(let message) = model.search.phase {
                RetryStateView(title: "Search Failed", message: message, retry: model.retrySearch)
            }
        }
        .navigationTitle(model.search.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    // An ask has no spelling to check; rewording or a wider map helps more.
    private var noResults: some View {
        let message = model.search.summary == nil ? "Check the spelling or try a new search."
                                                  : "Try asking another way, or zoom the map out."
        return ContentUnavailableView("No Results for “\(model.search.title)”", systemImage: "magnifyingglass",
                                      description: Text(message))
    }
}

#Preview("With reviews data") {
    NavigationStack {
        SearchResultsView()
    }
    .previewEnvironment { $0.search.preview(Recommendation.samples, titled: "Fast Food") }
}

#Preview("No reviews data") {
    NavigationStack {
        SearchResultsView()
    }
    .previewEnvironment { $0.search.preview(Recommendation.samples.map { Recommendation(place: $0.place, routeFit: $0.routeFit) },
                                            titled: "Fast Food") }
}

#Preview("Ask results") {
    NavigationStack {
        SearchResultsView()
    }
    .previewEnvironment { model in
        model.canAsk = true
        let intent = SearchIntent(query: "restaurant", category: .restaurant,
                                  scope: .alongRoute(maxDetourMinutes: 10, avoidTolls: false),
                                  preferences: ["fun", "good for groups"], request: "Fun dinner for a group")
        model.search.preview(Recommendation.samples, titled: "Fun dinner for a group",
                             rankedBy: intent, summary: intent.summary)
    }
}

#Preview("Ask with no results") {
    NavigationStack {
        SearchResultsView()
    }
    .previewEnvironment { model in
        model.canAsk = true
        let intent = SearchIntent(query: "restaurant", category: .restaurant,
                                  scope: .alongRoute(maxDetourMinutes: 10, avoidTolls: false),
                                  preferences: ["fun", "good for groups"], request: "Fun dinner for a group")
        model.search.preview([], titled: "Fun dinner for a group", rankedBy: intent, summary: intent.summary)
    }
}

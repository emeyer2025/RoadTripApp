//
//  SearchResultsView.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/23/26.
//

import SwiftUI

// Results for a search or a category chip. Each row opens that place's detail.
// Long searches fill in as they go: status on top, stops as they're found, skeletons until the first one.
struct SearchResultsView: View {
    @Environment(MapHomeViewModel.self) private var model

    var body: some View {
        List {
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
            } footer: {
                if model.search.results.contains(where: { $0.facts != nil }) {
                    FoursquareAttribution()
                }
            }
        }
        .animation(.default, value: model.search.results.map(\.id))
        .overlay {
            switch model.search.phase {
            case .idle, .loading:
                EmptyView()
            case .failed(let message):
                RetryStateView(title: "Search Failed", message: message, retry: model.retrySearch)
            case .loaded(let found):
                if found.isEmpty {
                    ContentUnavailableView.search(text: model.search.title)
                }
            }
        }
        .navigationTitle(model.search.title)
        .navigationBarTitleDisplayMode(.inline)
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

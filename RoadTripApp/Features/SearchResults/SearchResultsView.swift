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
    @Environment(SettingsStore.self) private var settings

    var body: some View {
        List {
            if case .loading(let status, let found) = model.search.phase {
                LoadingStatusRow(text: status, isSlow: model.search.isSlow)
                if found.isEmpty {
                    ForEach(0..<4, id: \.self) { _ in
                        RecommendationSkeleton()
                    }
                }
            }

            ForEach(model.search.results) { recommendation in
                NavigationLink(value: MapHomeViewModel.Route.place(recommendation.id)) {
                    RecommendationCard(recommendation: recommendation,
                                       showsGasPrice: settings.settings.showGasPrices)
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

#Preview {
    NavigationStack {
        SearchResultsView()
    }
    .previewEnvironment { $0.search.preview(Recommendation.samples, titled: "Fast Food") }
}

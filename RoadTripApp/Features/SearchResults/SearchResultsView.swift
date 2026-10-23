//
//  SearchResultsView.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/23/26.
//

import SwiftUI

// Results for a search or a category chip. Each row opens that place's detail.
struct SearchResultsView: View {
    @Environment(MapHomeViewModel.self) private var model

    var body: some View {
        List(model.search.results) { recommendation in
            NavigationLink(value: MapHomeViewModel.Route.place(recommendation.id)) {
                RecommendationCard(recommendation: recommendation)
            }
        }
        .overlay {
            status
        }
        .navigationTitle(model.search.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private var status: some View {
        switch model.search.phase {
        case .idle:
            EmptyView()
        case .loading:
            ProgressView()
        case .failed(let message):
            ContentUnavailableView("Search Failed", systemImage: "exclamationmark.triangle",
                                   description: Text(message))
        case .loaded(let found):
            if found.isEmpty {
                ContentUnavailableView.search(text: model.search.title)
            }
        }
    }
}

#Preview {
    let model = MapHomeViewModel()
    model.search.preview(Recommendation.samples, titled: "Fast Food")
    return NavigationStack {
        SearchResultsView()
    }
    .environment(model)
}

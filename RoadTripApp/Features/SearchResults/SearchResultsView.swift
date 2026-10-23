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
        List(model.results) { recommendation in
            NavigationLink(value: MapHomeViewModel.Route.place(recommendation.id)) {
                RecommendationCard(recommendation: recommendation)
            }
        }
        .overlay {
            if model.results.isEmpty {
                ContentUnavailableView.search(text: model.resultsTitle)
            }
        }
        .navigationTitle(model.resultsTitle)
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    let model = MapHomeViewModel()
    model.search(.fastFood)
    return NavigationStack {
        SearchResultsView()
    }
    .environment(model)
}

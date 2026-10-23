//
//  SearchViewModel.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/23/26.
//

import MapKit
import Observation

// Runs searches and holds their results. Where the sheet goes and what the camera shows stay in MapHomeViewModel.
@MainActor
@Observable
final class SearchViewModel {
    enum Phase {
        case idle
        case loading
        case loaded([Recommendation])
        case failed(String)
    }

    var query = "" {
        didSet { completer.update(query: query, in: region) }
    }
    // The visible map. Suggestions and nearby searches look here first.
    var region: MKCoordinateRegion?

    private(set) var title = ""
    private(set) var phase: Phase = .idle

    private let completer = SearchCompleter()
    private let service = RecommendationService()

    var suggestions: [MKLocalSearchCompletion] {
        completer.suggestions
    }

    var results: [Recommendation] {
        if case .loaded(let found) = phase { found } else { [] }
    }

    func run(_ intent: SearchIntent,
             titled title: String,
             route: RouteGeometry?,
             from location: CLLocationCoordinate2D?) async -> [Recommendation] {
        await load(titled: title) { try await $0.recommendations(for: intent, route: route, from: location) }
    }

    func run(_ suggestion: MKLocalSearchCompletion) async -> [Recommendation] {
        await load(titled: suggestion.title) { try await $0.recommendations(for: suggestion) }
    }

    func clear() {
        query = ""
        title = ""
        phase = .idle
    }

    // A cancelled search returns nothing and leaves `phase` to the search that replaced it.
    private func load(titled title: String,
                      _ fetch: (RecommendationService) async throws -> [Recommendation]) async -> [Recommendation] {
        self.title = title
        phase = .loading
        do {
            let found = try await fetch(service)
            try Task.checkCancellation()
            phase = .loaded(found)
            return found
        } catch {
            if !Task.isCancelled {
                phase = .failed(error.localizedDescription)
            }
            return []
        }
    }
}

#if DEBUG
extension SearchViewModel {
    // Lets previews show results without a network search.
    func preview(_ recommendations: [Recommendation], titled title: String) {
        self.title = title
        phase = .loaded(recommendations)
    }
}
#endif

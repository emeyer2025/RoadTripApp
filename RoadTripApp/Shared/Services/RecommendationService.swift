//
//  RecommendationService.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/23/26.
//

import MapKit

// Turns a SearchIntent into Recommendations. Chips, the search bar, and (later) AI search all come through here.
struct RecommendationService {
    private let placeSearch = PlaceSearchService()

    func recommendations(for intent: SearchIntent) async throws -> [Recommendation] {
        switch intent.scope {
        case .near(let region):
            let items = try await placeSearch.findDestinations(query: intent.query,
                                                               categories: intent.category?.poiCategories,
                                                               in: region)
            return items.map { Recommendation(place: Place(mapItem: $0, category: intent.category)) }
        case .alongRoute:
            // TODO: search along the route
            return []
        }
    }

    // A suggestion can match one place (an address) or many ("Chick-fil-A").
    func recommendations(for suggestion: MKLocalSearchCompletion) async throws -> [Recommendation] {
        try await placeSearch.search(for: suggestion).map { Recommendation(place: Place(mapItem: $0)) }
    }
}

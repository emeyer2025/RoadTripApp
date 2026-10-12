//
//  DestinationSearchViewModel.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/12/26.
//

import Foundation
import MapKit
import Observation

@MainActor
@Observable
final class DestinationSearchViewModel {
    var query = "" {
        didSet { completer.update(query: query, in: nil) }
    }
    var errorMessage: String?

    private let completer = SearchCompleter()
    private let placeSearch = PlaceSearchService()

    var suggestions: [MKLocalSearchCompletion] {
        completer.suggestions
    }

    // Turns an autocomplete suggestion into a real place.
    func resolve(_ suggestion: MKLocalSearchCompletion) async -> MKMapItem? {
        do {
            return try await placeSearch.search(for: suggestion).first
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }
}

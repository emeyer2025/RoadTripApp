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
        didSet {
            completer.update(query: query, in: region)
            choices = []
        }
    }
    var errorMessage: String?
    // Places that matched one suggestion, e.g. every nearby "Chick-fil-A". The user picks one.
    private(set) var choices: [MKMapItem] = []

    private let region: MKCoordinateRegion?
    private let completer = SearchCompleter()
    private let placeSearch = PlaceSearchService()

    // Suggestions favor this area, usually the visible map.
    init(region: MKCoordinateRegion?) {
        self.region = region
    }

    var suggestions: [MKLocalSearchCompletion] {
        completer.suggestions
    }

    // Turns a suggestion into a place. If several match, fills `choices` and returns nil.
    func resolve(_ suggestion: MKLocalSearchCompletion) async -> MKMapItem? {
        do {
            let items = try await placeSearch.search(for: suggestion)
            if items.count == 1 { return items[0] }
            choices = items
            return nil
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }
}

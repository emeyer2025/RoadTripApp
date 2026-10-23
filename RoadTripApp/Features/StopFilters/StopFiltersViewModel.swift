//
//  StopFiltersViewModel.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/12/26.
//

import Foundation
import Observation

@MainActor
@Observable
final class StopFiltersViewModel {
    var selectedCategories: Set<PlaceCategory> = []
    var maxDetourMinutes = 10

    func toggle(_ category: PlaceCategory) {
        if selectedCategories.contains(category) {
            selectedCategories.remove(category)
        } else {
            selectedCategories.insert(category)
        }
    }

    // What the map screen will search for.
    var intents: [SearchIntent] {
        PlaceCategory.allCases
            .filter { selectedCategories.contains($0) }
            .map { SearchIntent(query: $0.searchQuery,
                                category: $0,
                                scope: .alongRoute(maxDetourMinutes: maxDetourMinutes),
                                preferences: []) }
    }
}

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
    let allCategories = ["gas", "coffee", "fast food"]

    var selectedCategories: Set<String> = []
    var maxDetourMinutes = 10

    func toggle(_ category: String) {
        if selectedCategories.contains(category) {
            selectedCategories.remove(category)
        } else {
            selectedCategories.insert(category)
        }
    }

    // What the map screen will search for.
    var requests: [StopRequest] {
        selectedCategories.sorted().map {
            StopRequest(category: $0, maxDetourMinutes: maxDetourMinutes, preferences: [])
        }
    }
}

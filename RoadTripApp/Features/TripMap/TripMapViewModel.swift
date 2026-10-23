//
//  TripMapViewModel.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/6/26.
//

import Foundation
import Observation

@MainActor
@Observable
final class TripMapViewModel {
    var recommendations: [Recommendation] = Recommendation.samples
    var selectedID: Recommendation.ID?
    var isShowingFilters = false
    var isShowingPlaceDetail = false

    var selectedRecommendation: Recommendation? {
        recommendations.first { $0.id == selectedID }
    }
}

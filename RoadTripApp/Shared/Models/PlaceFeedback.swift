//
//  PlaceFeedback.swift
//  RoadTripApp
//

import Foundation

// A place the user went to, with an optional thumbs up or down. One row in `place_feedback` (added later).
struct PlaceFeedback: Identifiable, Codable {
    let place: Place
    var liked: Bool? = nil      // nil = been here, no thumbs yet
    var visitedAt: Date = .now

    var id: Place.ID { place.id }
}

extension PlaceFeedback {
    // Uses the sample recommendations' places so ranking tests can match them.
    static let samples: [PlaceFeedback] = [
        PlaceFeedback(place: Recommendation.samples[3].place, liked: true),   // Chick-fil-A 👍
        PlaceFeedback(place: Recommendation.samples[2].place, liked: false),  // Starbucks 👎
        PlaceFeedback(place: Recommendation.samples[1].place)                 // Time-Out, no thumbs
    ]
}

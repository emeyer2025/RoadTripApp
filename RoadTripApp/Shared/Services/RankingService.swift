//
//  RankingService.swift
//  RoadTripApp
//

import Foundation

// One line of a place's score, so the "why" is built from real numbers.
struct ScorePart: Equatable {
    enum Kind { case rating, detour, taste, history, timing, unconfirmed }
    let kind: Kind
    let points: Double     // negative for `unconfirmed`
    let detail: String     // "9.0/10", "6 min", "date night"
}

// A place that passed the rules, with its score.
struct RankedPlace: Identifiable {
    let recommendation: Recommendation
    let score: Double      // 0–100
    let parts: [ScorePart]

    var id: Place.ID { recommendation.id }
}

// Orders search results by points. Plain Swift, not AI, so the same input always ranks the same way.
struct RankingService {
    // Placeholder: keeps the incoming order and drops nothing until real scoring lands.
    // `now` is passed in so "closed when you'd arrive" can be tested at a fixed time.
    func rank(_ candidates: [Recommendation],
              intent: SearchIntent,
              settings: UserSettings,
              feedback: [PlaceFeedback],
              now: Date = .now) -> [RankedPlace] {
        candidates.map { RankedPlace(recommendation: $0, score: 0, parts: []) }
    }
}

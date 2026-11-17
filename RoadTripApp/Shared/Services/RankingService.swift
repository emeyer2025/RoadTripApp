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

// Word matching for Favorites, Avoid, and preferences, and chain names for thumbs up.
extension RankingService {
    // Text as plain words: case and accents folded, apostrophes dropped ("McDonald's" → "mcdonalds"),
    // and every other symbol a break ("Chick-fil-A" → "chick fil a").
    static func words(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .lowercased()
            .replacingOccurrences(of: "['’]", with: "", options: .regularExpression)
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }

    // True when the phrase's words appear together, in order, in one of the texts.
    // "Thai" matches "Thai Restaurant" but not "Thailand Tires".
    static func matches(_ phrase: String, in texts: [[String]]) -> Bool {
        let target = words(phrase)
        guard !target.isEmpty else { return false }
        return texts.contains { text in
            text.count >= target.count
                && (0...(text.count - target.count)).contains { Array(text[$0 ..< $0 + target.count]) == target }
        }
    }

    // "Chick-fil-A – Eastgate" → "chick fil a", so a thumbs up carries to the chain's other locations.
    static func chainName(_ name: String) -> String {
        var chain = name
        for separator in [" – ", " — ", " - "] {
            if let range = chain.range(of: separator) { chain = String(chain[..<range.lowerBound]) }
        }
        return words(chain).joined(separator: " ")
    }
}

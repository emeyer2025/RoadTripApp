//
//  AskParser.swift
//  RoadTripApp
//

import Foundation

// Keyword rules for a plain-language ask. Must-haves and the detour limit always come from here, never
// the on-device model: they remove places, so they must be exactly what you typed. When the model can't
// run, the category and search words come from here too.
enum AskParser {
    static func mustHaves(in text: String) -> [MustHave] {
        let words = [RankingService.words(text)]
        return MustHave.allCases.filter { mustHave in
            phrases(for: mustHave).contains { RankingService.matches($0, in: words) }
        }
    }

    // A switch, so a new MustHave can't be forgotten here.
    private static func phrases(for mustHave: MustHave) -> [String] {
        switch mustHave {
        case .driveThru: return ["drive thru", "drive through", "drivethru", "drivethrough"]
        case .openNow: return ["open now", "open right now", "still open", "thats open", "currently open"]
        }
    }

    // "under 10 min", "15 minutes", "5-minute": the most minutes off the route you'll go, 1–60.
    // "in the next 20 minutes" is about when, not how far off, so it's skipped.
    static func maxDetour(in text: String) -> Int? {
        let pattern = try! Regex(#"\b(next\s+)?(\d{1,3})\s*-?\s*(?:mins?|minutes?)\b"#)
        for match in text.lowercased().matches(of: pattern) {
            guard match.output[1].substring == nil,
                  let number = match.output[2].substring, let minutes = Int(number),
                  (1...60).contains(minutes) else { continue }
            return minutes
        }
        return nil
    }

    // Checked in this order, so "drive through coffee" is Coffee and "fast food" isn't Restaurant.
    private static let categoryWords: [(PlaceCategory, [String])] = [
        (.gas, ["gas", "fuel", "fill up", "tank", "diesel"]),
        (.coffee, ["coffee", "latte", "espresso", "cappuccino", "cafe", "cold brew", "mocha"]),
        (.fastFood, ["fast food", "drive thru", "drive through", "quick bite", "burger", "burgers", "fries",
                     "chicken sandwich", "nuggets"]),
        (.restaurant, ["restaurant", "food", "eat", "dinner", "lunch", "meal", "bite"] + dishes),
    ]

    static func category(in text: String) -> PlaceCategory? {
        let words = [RankingService.words(text)]
        return categoryWords.first { _, phrases in phrases.contains { RankingService.matches($0, in: words) } }?.0
    }

    // Dish words a map search understands better than "restaurant".
    private static let dishes = ["bbq", "barbecue", "tacos", "taco", "sushi", "pizza", "burger", "burgers",
                                 "chicken sandwich", "wings", "ramen", "pho", "seafood", "steak", "breakfast",
                                 "brunch", "thai", "mexican", "chinese", "italian", "indian"]

    // The map search for an ask: up to two dish words, or the category's own search, or the text itself.
    static func searchWords(in text: String, category: PlaceCategory?) -> String {
        let words = [RankingService.words(text)]
        let found = dishes.filter { RankingService.matches($0, in: words) }.prefix(2)
        if !found.isEmpty { return found.joined(separator: " ") }
        return category?.searchQuery ?? text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

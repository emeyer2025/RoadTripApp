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

    // "cheap tacos near me": here, not down the road, even during a trip.
    static func wantsNearby(_ text: String) -> Bool {
        let words = [RankingService.words(text)]
        return nearbyPhrases.contains { RankingService.matches($0, in: words) }
    }

    private static let nearbyPhrases = ["near me", "nearby", "near here", "around here", "around me",
                                        "close by", "closeby", "close to me"]

    // A switch, so a new MustHave can't be forgotten here.
    private static func phrases(for mustHave: MustHave) -> [String] {
        switch mustHave {
        case .driveThru: return ["drive thru", "drive through", "drivethru", "drivethrough"]
        case .openNow: return ["open now", "open right now", "still open", "thats open", "currently open"]
        }
    }

    // "under 10 min", "15 minutes", "5-minute", or the same in words ("ten minutes", "twenty-five min"):
    // the most minutes off the route you'll go, 1–60.
    // "in the next 20 minutes" (or "next ten") is about when, not how far off, so it's skipped.
    static func maxDetour(in text: String) -> Int? {
        let pattern = try! Regex(#"\b(next\s+)?(\d{1,3})\s*-?\s*(?:mins?|minutes?)\b"#)
        for match in plainNumbers(text.lowercased()).matches(of: pattern) {
            guard match.output[1].substring == nil,
                  let number = match.output[2].substring, let minutes = Int(number),
                  (1...60).contains(minutes) else { continue }
            return minutes
        }
        return nil
    }

    private static let units = ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine"]
    private static let teens = ["ten", "eleven", "twelve", "thirteen", "fourteen", "fifteen",
                                "sixteen", "seventeen", "eighteen", "nineteen"]
    private static let tens = ["twenty", "thirty", "forty", "fifty", "sixty"]
    private static let numberWords: [String: Int] = Dictionary(uniqueKeysWithValues:
        (units + teens).enumerated().map { ($1, $0 + 1) } + tens.enumerated().map { ($1, $0 * 10 + 20) })

    // Number words to digits ("twenty-five" → "25"), hours to minutes ("half an hour" → "30 minutes"),
    // and typographic hyphens to "-", so the minutes rule reads them all alike. Lowercase text only.
    // English only, up to sixty; larger numbers are out of range anyway.
    static func plainNumbers(_ text: String) -> String {
        // Pasted text can have a non-breaking hyphen, which would split "twenty‑five" into 20 and 5.
        let text = text.replacing(try! Regex("[‐‑‒–]"), with: "-")
        // Tens first, so "twenty five" is 25 and not "20 5". \b keeps "often" and "someone" as they are.
        let tensAndUnit = try! Regex(#"\b(\#(tens.joined(separator: "|")))(?:[\s-]+(\#(units.joined(separator: "|"))))?\b"#)
        let single = try! Regex(#"\b(\#((units + teens).joined(separator: "|")))\b"#)
        let digits = text
            .replacing(tensAndUnit) { match in
                let ten = match.output[1].substring.flatMap { numberWords[String($0)] } ?? 0
                let unit = match.output[2].substring.flatMap { numberWords[String($0)] } ?? 0
                return String(ten + unit)
            }
            .replacing(single) { match in
                match.output[1].substring.flatMap { numberWords[String($0)] }.map(String.init) ?? ""
            }
        return minutes(fromHours: digits)
    }

    // After number words, so "one hour" is already "1 hour". The 90-minute forms go first, so "an hour
    // and a half" isn't read as 60 and "1 and a half hours" isn't read as 30; 90 is over the limit, so
    // those asks are ignored. "next hour" has no "an", so it's skipped like "next 20 minutes".
    private static func minutes(fromHours text: String) -> String {
        let hour = #"(?:hours?|hrs?)"#
        let ninety = try! Regex(#"\b(?:an?|1)\s+\#(hour)\s+and\s+a\s+half\b|\b1\s+and\s+a\s+half\s+\#(hour)\b"#)
        let half = try! Regex(#"\bhalf[\s-]+(?:an?[\s-]+)?\#(hour)\b"#)
        let whole = try! Regex(#"\b(?:an?|1)\s+\#(hour)\b"#)
        return text
            .replacing(ninety, with: "90 minutes")
            .replacing(half, with: "30 minutes")
            .replacing(whole, with: "60 minutes")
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

    // Dish words a map search understands better than "restaurant". "bbq" also finds "barbecue" and
    // "bar-b-q" (RankingService.sameFood), so they aren't listed: two would make the search "bbq barbecue".
    private static let dishes = ["bbq", "tacos", "taco", "sushi", "pizza", "burger", "burgers",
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

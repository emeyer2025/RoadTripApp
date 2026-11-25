//
//  RankingService.swift
//  RoadTripApp
//

import CoreLocation
import Foundation

// One line of a place's score, so the "why" is built from real numbers.
struct ScorePart: Equatable {
    enum Kind { case rating, detour, asked, taste, history, fit, timing, unconfirmed }
    let kind: Kind
    let points: Double     // negative for `unconfirmed`, `fit` no, and a dislike
    let detail: String     // "9.0/10", "6 min", "bbq", "BBQ", "you liked it"
}

// A place that passed the rules, with its score.
struct RankedPlace: Identifiable {
    let recommendation: Recommendation
    let score: Double      // 0–100
    let parts: [ScorePart]

    var id: Place.ID { recommendation.id }

    // You disliked this place. It still shows, last, so it's there when it's the only gas for miles.
    var isDisliked: Bool {
        parts.contains { $0.kind == .history && $0.points < 0 }
    }

    // "Matches BBQ · you liked another location": the two taste and history parts that earned the most,
    // for the reason line when the AI judge has none. Rating and detour are left out because the
    // card already shows both, and `asked` because the summary already says what you asked for. Nil when neither scored, so the card shows the address instead.
    var fallbackReason: String? {
        // Says why it's at the bottom.
        if isDisliked { return "You disliked it" }
        let reasons = parts.enumerated()
            .filter { [.taste, .history].contains($0.element.kind) && $0.element.points > 0 }
            .sorted { $0.element.points != $1.element.points ? $0.element.points > $1.element.points : $0.offset < $1.offset }
            .prefix(2)
            .map(\.element.phrase)
        guard !reasons.isEmpty else { return nil }
        let line = reasons.joined(separator: " · ")
        return line.prefix(1).uppercased() + line.dropFirst()
    }

    // The card's reason line: the AI judge's reason when it says the place fits, then a reason the
    // place already had, then the fallback.
    var reason: String? {
        if let judgment = recommendation.judgment, judgment.fit == .yes, let reason = judgment.reason { return reason }
        return recommendation.reason ?? fallbackReason
    }
}

private extension ScorePart {
    // How a part reads inside a reason line.
    var phrase: String {
        kind == .taste ? "matches \(detail)" : detail
    }
}

// Orders search results by points. Plain Swift, not AI, so the same input always ranks the same way.
struct RankingService {
    // Every number in the scoring table, so tuning is a one-line change. The README explains each.
    enum Points {
        static let rating = 30.0            // a 10/10 place
        static let missingRating = 15.0     // neutral: half of `rating`
        static let detour = 25.0            // a 0-minute detour; the max detour gets 0
        static let asked = 20.0             // the food you asked for (any spelling) is in the name or Foursquare categories
        static let favorite = 10.0
        static let preference = 10.0
        static let likedPlace = 15.0
        static let likedChain = 5.0         // a thumbs up at another location of the same chain
        static let disliked = -30.0         // also always ranks after places you didn't dislike
        static let fitYes = 15.0            // the AI judge says it fits your mood words
        static let fitNo = -15.0            // says it doesn't: drops lower, never removed
        static let unconfirmed = -10.0      // each must-have the data can't confirm
    }

    // `now` is for "closed when you'd arrive" later. For now a place is removed only if it's closed now.
    func rank(_ candidates: [Recommendation],
              intent: SearchIntent,
              settings: UserSettings,
              feedback: [PlaceFeedback],
              now: Date = .now) -> [RankedPlace] {
        // `place_feedback` has one row per place, but a duplicate shouldn't crash ranking.
        let visits = Dictionary(feedback.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let likedChains = Set(feedback.filter { $0.liked == true }.map { Self.chainName($0.place.name) })
            .subtracting([""])
        var center: CLLocationCoordinate2D?
        if case .near(let region) = intent.scope { center = region.center }
        return candidates
            .compactMap { ranked($0, intent: intent, settings: settings, visits: visits, likedChains: likedChains) }
            .sorted { Self.ranksHigher($0, $1, near: center) }
    }

    // Nil when a rule removes the place; otherwise its score and the parts that make it up.
    private func ranked(_ recommendation: Recommendation, intent: SearchIntent, settings: UserSettings,
                        visits: [Place.ID: PlaceFeedback], likedChains: Set<String>) -> RankedPlace? {
        let facts = recommendation.facts
        let texts = ([recommendation.place.name] + (facts?.categories ?? [])).map(Self.words)
        let visit = visits[recommendation.id]
        let detour = recommendation.routeFit?.detourMinutes
        let query = [Self.words(intent.query)]
        var maxDetour: Int?
        if case .alongRoute(let limit, _) = intent.scope { maxDetour = limit }

        // Rule 1: remove.
        if let detour, let maxDetour, detour > maxDetour { return nil }
        if intent.mustHaves.contains(where: { facts?.has($0) == false }) { return nil }
        if facts?.isOpenNow == false { return nil }
        // Avoid doesn't apply to what you asked for: avoid "McDonald's", then ask for one, and it still shows.
        if settings.avoid.contains(where: { Self.matches($0, in: texts) && !Self.matches($0, in: query) }) { return nil }

        // Rule 2: score.
        var parts: [ScorePart] = []

        if let rating = facts?.rating {
            let rating = min(max(rating, 0), 10)
            parts.append(ScorePart(kind: .rating, points: rating * Points.rating / 10,
                                   detail: String(format: "%.1f/10", rating)))
        } else {
            parts.append(ScorePart(kind: .rating, points: Points.missingRating, detail: "no rating"))
        }

        // No route fit, no detour points. In a `.near` search that's every place, so the order doesn't
        // change. Along a route it's a drive time still loading, which ranks like the max detour until known.
        if let detour, let maxDetour {
            let minutes = min(max(detour, 0), maxDetour)
            let points = maxDetour > 0 ? Points.detour * Double(maxDetour - minutes) / Double(maxDetour) : Points.detour
            parts.append(ScorePart(kind: .detour, points: points, detail: "\(detour) min"))
        }

        // "bbq" in "Hursey's Bar-B-Q" (another spelling) or its "BBQ Joint". Skipped when the search is
        // only the category's ("restaurant", "coffee"): every result matches that, so chips are unaffected.
        if intent.query != intent.category?.searchQuery, Self.matches(intent.query, in: texts) {
            parts.append(ScorePart(kind: .asked, points: Points.asked, detail: intent.query))
        }

        if let favorite = settings.favorites.first(where: { Self.matches($0, in: texts) }) {
            parts.append(ScorePart(kind: .taste, points: Points.favorite, detail: favorite))
        }
        // A word match. In an ask, the AI judge also reads them and adds a fit part below.
        if let preference = intent.preferences.first(where: { Self.matches($0, in: texts) }) {
            parts.append(ScorePart(kind: .taste, points: Points.preference, detail: preference))
        }

        if visit?.liked == true {
            parts.append(ScorePart(kind: .history, points: Points.likedPlace, detail: "you liked it"))
        } else if visit?.liked == false {
            parts.append(ScorePart(kind: .history, points: Points.disliked, detail: "you disliked it"))
        } else if likedChains.contains(Self.chainName(recommendation.place.name)) {
            parts.append(ScorePart(kind: .history, points: Points.likedChain, detail: "you liked another location"))
        }

        // Only an ask with mood words is judged; maybe adds nothing.
        switch recommendation.judgment?.fit {
        case .yes: parts.append(ScorePart(kind: .fit, points: Points.fitYes, detail: "fits"))
        case .no: parts.append(ScorePart(kind: .fit, points: Points.fitNo, detail: "doesn't fit"))
        case .maybe, nil: break
        }

        // In `MustHave` order, and once each even if the intent repeats one.
        for mustHave in MustHave.allCases where intent.mustHaves.contains(mustHave) && facts?.has(mustHave) == nil {
            parts.append(ScorePart(kind: .unconfirmed, points: Points.unconfirmed, detail: mustHave.label))
        }

        let total = parts.reduce(0) { $0 + $1.points }
        return RankedPlace(recommendation: recommendation, score: min(max(total, 0), 100), parts: parts)
    }

    // Rule 3: places you disliked last, since points alone can't promise that once scores bottom out at 0.
    // Then higher score first, then nearer up the road, then nearer the middle of the map (a nearby
    // search), then place ID, so ties never swap between runs. Before reviews data, every place in a
    // nearby search ties, and ID alone would put them in a meaningless order.
    private static func ranksHigher(_ a: RankedPlace, _ b: RankedPlace, near center: CLLocationCoordinate2D?) -> Bool {
        if a.isDisliked != b.isDisliked { return b.isDisliked }
        if a.score != b.score { return a.score > b.score }
        let aMiles = a.recommendation.routeFit?.milesAhead ?? .infinity
        let bMiles = b.recommendation.routeFit?.milesAhead ?? .infinity
        if aMiles != bMiles { return aMiles < bMiles }
        if let center {
            let aMeters = meters(from: center, to: a.recommendation.place.coordinate)
            let bMeters = meters(from: center, to: b.recommendation.place.coordinate)
            if aMeters != bMeters { return aMeters < bMeters }
        }
        return a.id < b.id
    }

    private static func meters(from a: CLLocationCoordinate2D, to b: CLLocationCoordinate2D) -> CLLocationDistance {
        CLLocation(latitude: a.latitude, longitude: a.longitude).distance(from: CLLocation(latitude: b.latitude, longitude: b.longitude))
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

    // True when the phrase's words, or another spelling of them, appear together, in order, in one of
    // the texts. "Thai" matches "Thai Restaurant" but not "Thailand Tires"; "bbq" matches "Bar-B-Q".
    static func matches(_ phrase: String, in texts: [[String]]) -> Bool {
        let target = words(phrase)
        guard !target.isEmpty else { return false }
        return spellings(of: target).contains { target in
            texts.contains { text in
                text.count >= target.count
                    && (0...(text.count - target.count)).contains { Array(text[$0 ..< $0 + target.count]) == target }
            }
        }
    }

    // Spellings of one food, so asking for (or avoiding) "bbq" finds "Hursey's Bar-B-Q" even when
    // Foursquare has no "BBQ Joint" for it. A short, hand-picked list, not a fuzzy matcher. Written as
    // `words` makes them, so "Bar-B-Q" is "bar b q".
    private static let sameFood: [[String]] = [
        ["bbq", "bar b q", "barbecue", "barbeque", "bar b que"],
    ]

    // The words, plus their other spellings when the whole phrase is one in `sameFood`.
    private static func spellings(of target: [String]) -> [[String]] {
        let phrase = target.joined(separator: " ")
        guard let group = sameFood.first(where: { $0.contains(phrase) }) else { return [target] }
        return group.map(words)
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

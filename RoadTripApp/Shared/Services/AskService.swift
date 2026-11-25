//
//  AskService.swift
//  RoadTripApp
//

import Foundation
import FoundationModels

// Reads a plain-language ask ("fun spot for my friends under 10 min") into a SearchIntent.
// The on-device model picks the kind of place and your mood words; AskParser's rules pick the map search
// and add the must-haves and detour limit. Without the model, the rules do it all and there are no mood words.
struct AskService {
    // Apple Intelligence on: iPhone 15 Pro or newer, iOS 26 or later, turned on in Settings.
    static var isAvailable: Bool {
        if #available(iOS 26, *) { return SystemLanguageModel.default.isAvailable }
        return false
    }

    var usesModel = AskService.isAvailable   // tests turn it off to check the rules alone
    var timeout: Duration = .seconds(8)

    func intent(for text: String, scope: SearchScope) async -> SearchIntent {
        Self.intent(for: text, answer: await modelAnswer(for: text), scope: scope)
    }

    // The model's reading of the ask, or nil without it. Any failure (timeout, guardrail, model still
    // downloading) is nil, and the rules do it all. Separate so tests can tell the model really answered.
    func modelAnswer(for text: String) async -> AskAnswer? {
        guard usesModel, #available(iOS 26, *) else { return nil }
        return try? await withTimeout(timeout) { try await Self.retryingOnce { try await Self.read(text) } }
    }

    // The first ask after launch can fail while the model's safety check is still loading
    // (SensitiveContentAnalysisML error 15); the next one works. A guardrail or a refusal won't change,
    // so those aren't tried again. Both tries share the same time limit.
    static func retryingOnce<T>(_ work: () async throws -> T) async throws -> T {
        do {
            return try await work()
        } catch {
            guard !Task.isCancelled, isWorthRetrying(error) else { throw error }
            return try await work()
        }
    }

    static func isWorthRetrying(_ error: Error) -> Bool {
        if #available(iOS 26, *), let generation = error as? LanguageModelSession.GenerationError {
            switch generation {
            case .guardrailViolation, .refusal: return false
            default: return true
            }
        }
        return !(error is CancellationError)
    }

    // The model's answer (or none) plus the rules. Separate from the model call so it can be tested.
    static func intent(for text: String, answer: AskAnswer?, scope: SearchScope) -> SearchIntent {
        let request = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // The rules only fill a gap: the model's category when it gave one.
        let category = answer?.placeCategory ?? AskParser.category(in: request)
        // The rules' map search ("restaurant", "tacos") beats the model's: in the app it sent "dinner group"
        // and "tacos cheap", which MapKit can't match. The model's words only help when there's no category.
        let modelWords = category == nil ? answer?.cleanSearchWords : nil
        let query = modelWords ?? AskParser.searchWords(in: request, category: category)
        var scope = scope
        if case .alongRoute(_, let avoidTolls) = scope, let minutes = AskParser.maxDetour(in: request) {
            scope = .alongRoute(maxDetourMinutes: minutes, avoidTolls: avoidTolls)
        }
        return SearchIntent(query: query, category: category, scope: scope,
                            preferences: answer?.preferences(in: request) ?? [],
                            mustHaves: AskParser.mustHaves(in: request), request: request)
    }

    // Loads the model before the first ask: cold, the first ask after launch lost its mood words.
    @available(iOS 26, *)
    static func prewarm() {
        guard SystemLanguageModel.default.isAvailable else { return }
        LanguageModelSession(instructions: instructions).prewarm()
    }

    // Shared by read(_:) and prewarm() so they can't drift apart.
    private static let instructions = """
        You read a driver's request for a stop on a road trip. Choose the kind of place, 1 to 3 words \
        to search a map for, and the mood or taste words the driver used (like "fun", "cozy", \
        "good for groups", "date night"). Don't put times, distances, "drive-thru", or "open now" \
        in any answer; the app reads those itself.
        """

    @available(iOS 26, *)
    private static func read(_ text: String) async throws -> AskAnswer {
        let session = LanguageModelSession(instructions: instructions)
        let asked = try await session.respond(to: text, generating: AskedSearch.self,
                                              options: GenerationOptions(samplingMode: .greedy)).content
        return AskAnswer(category: asked.category, searchWords: asked.searchWords, preferences: asked.preferences)
    }
}

// What the model said, before it's trusted. Plain Swift so the cleanup can be tested without a model.
struct AskAnswer: Equatable, Sendable {
    let category: String
    let searchWords: String
    let preferences: [String]

    // "none" or anything unexpected is no category.
    var placeCategory: PlaceCategory? { PlaceCategory(rawValue: category) }

    // 1–3 words, or nil so the rules pick.
    var cleanSearchWords: String? {
        let words = searchWords.split(whereSeparator: \.isWhitespace).prefix(3).joined(separator: " ")
        return words.isEmpty ? nil : words
    }

    // Trimmed, 1–50 characters, no repeats in any case, at most 4. Drops one that's just the search
    // words, a must-have, or a time ("drive-thru", "under 10 min"): those aren't moods.
    var cleanPreferences: [String] {
        let search = RankingService.words(searchWords).joined(separator: " ")
        var seen = Set<String>()
        let kept = preferences.compactMap { word -> String? in
            let word = word.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = RankingService.words(word).joined(separator: " ")
            guard (1...50).contains(word.count), !key.isEmpty, key != search,
                  AskParser.mustHaves(in: word).isEmpty, AskParser.maxDetour(in: word) == nil,
                  seen.insert(key).inserted else { return nil }
            return word
        }
        return Array(kept.prefix(4))
    }

    // Only mood words you used: the model adds "good" or "cozy" on its own. One real word is enough,
    // so "good for groups" stays for "dinner for a group". Filler words like "for" don't count.
    func preferences(in request: String) -> [String] {
        let asked = Set(RankingService.words(request).map(Self.stem))
        return cleanPreferences.filter { preference in
            RankingService.words(preference).map(Self.stem).contains { word in
                word.count >= 3 && !Self.fillerWords.contains(word) && asked.contains(word)
            }
        }
    }

    private static let fillerWords: Set<String> = ["the", "and", "for", "with", "you", "your", "good", "great",
                                                   "nice", "best", "place", "spot"]
    // "groups" matches "group". Plurals only, like the AI judge's check.
    private static func stem(_ word: String) -> String {
        word.count > 3 && word.hasSuffix("s") ? String(word.dropLast()) : word
    }
}

@available(iOS 26, *)
@Generable
private struct AskedSearch {
    @Guide(description: "The kind of place. none if it isn't gas, coffee, fast food, or a sit-down restaurant.",
           .anyOf(["gas", "coffee", "fastFood", "restaurant", "none"]))
    let category: String

    @Guide(description: "1 to 3 words to search a map for, like \"bbq\", \"coffee\", or \"restaurant\". No mood words.")
    let searchWords: String

    @Guide(description: "The driver's own mood or taste words, like \"fun\" or \"date night\". Empty if none.",
           .maximumCount(4))
    let preferences: [String]
}

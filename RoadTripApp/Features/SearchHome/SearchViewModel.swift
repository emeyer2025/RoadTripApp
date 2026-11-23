//
//  SearchViewModel.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/23/26.
//

import MapKit
import Observation

// Runs searches and holds their results. Where the sheet goes and what the camera shows stay in MapHomeViewModel.
// A typed search keeps MapKit's order, like Apple Maps. A search that asks for something (a chip, or a
// plain-language ask) is ranked with your Favorites, Avoid list, and thumbs.
@MainActor
@Observable
final class SearchViewModel {
    enum Phase {
        case idle
        case loading(status: String, found: [Recommendation])
        case loaded([Recommendation])
        case failed(String)
    }

    var query = "" {
        didSet { completer.update(query: query, in: region) }
    }
    // The visible map. Suggestions and nearby searches look here first.
    var region: MKCoordinateRegion?

    private(set) var title = ""
    // What the results are ranked against. Nil keeps MapKit's order.
    private(set) var rankedBy: SearchIntent?
    // What an ask was understood as, shown under the title. Nil for chips and typed searches.
    private(set) var summary: String?
    private(set) var phase: Phase = .idle
    private(set) var isSlow = false
    // False while the step running is on the phone (the AI judge), so slowness isn't blamed on signal.
    private(set) var waitsOnNetwork = true

    // How long before the screen admits it's slow, then gives up.
    var slowAfter: Duration = .seconds(5)
    var timeoutAfter: Duration = .seconds(30)
    // Reads asks. Settable so tests can use the rules alone.
    var asker = AskService()

    private let completer = SearchCompleter()
    private let pipeline = SearchPipeline()
    // Ranked food and coffee searches add Foursquare's facts (ratings, open now, tips). Gas skips them:
    // the reviews aren't worth a paid call. Typed searches stay plain MapKit.
    private let pipelineWithFacts: SearchPipeline = {
        var pipeline = SearchPipeline()
        pipeline.source = FactsAddingSource()
        return pipeline
    }()
    private let ranking = RankingService()
    private let settings: SettingsStore
    private let feedback: FeedbackStore
    private var loadID = 0    // only the newest search may change `phase`
    private var watchdog: Task<Void, Never>?

    init(settings: SettingsStore, feedback: FeedbackStore) {
        self.settings = settings
        self.feedback = feedback
    }

    var suggestions: [MKLocalSearchCompletion] {
        completer.suggestions
    }

    var suggestionsDidFail: Bool {
        completer.didFail
    }

    // What the screens show: `found`, ranked when the search asked for it. Computed, so a new Favorite,
    // Avoid word, or thumbs changes the list right away.
    var results: [Recommendation] {
        ranked(found)
    }

    // Finished results, or whatever a long search has found so far, before ranking removes any.
    var found: [Recommendation] {
        switch phase {
        case .loaded(let found), .loading(_, let found): found
        case .idle, .failed: []
        }
    }

    // Tags on the cards: one for each must-have a ranked search asked for.
    var mustHaves: [MustHave] {
        rankedBy?.mustHaves ?? []
    }

    func run(_ intent: SearchIntent,
             titled title: String,
             ranked: Bool,
             summary: String? = nil,
             route: RouteGeometry?,
             from location: CLLocationCoordinate2D?) async -> [Recommendation] {
        // A snapshot for choosing which places get a drive time; `results` keeps ranking live after that.
        let inputs = ranked ? RankingInputs(settings: settings.settings, feedback: feedback.visits) : nil
        let chosen = ranked && intent.category != .gas ? pipelineWithFacts : pipeline
        let found = await load(titled: title, rankedBy: ranked ? intent : nil, summary: summary) { _, onProgress in
            try await chosen.recommendations(for: intent, rankedWith: inputs, route: route, from: location,
                                             onProgress: onProgress)
        }
        return self.ranked(found)
    }

    // A plain-language ask: the model reads it into an intent, then it runs as a ranked search.
    func ask(_ text: String, scope: SearchScope, route: RouteGeometry?,
             from location: CLLocationCoordinate2D?) async -> [Recommendation] {
        let id = finishLoading()
        title = text
        rankedBy = nil
        summary = nil
        phase = .loading(status: "Understanding your ask…", found: [])
        // Not under the watchdog: AskService has its own 8-second limit and falls back to keyword rules.
        let intent = await asker.intent(for: text, scope: scope)
        guard loadID == id, !Task.isCancelled else { return [] }
        return await run(intent, titled: text, ranked: true, summary: intent.summary, route: route, from: location)
    }

    func run(_ suggestion: MKLocalSearchCompletion) async -> [Recommendation] {
        await load(titled: suggestion.title) { pipeline, _ in
            try await pipeline.recommendations(for: suggestion)
        }
    }

    func clear() {
        query = ""
        title = ""
        rankedBy = nil
        summary = nil
        phase = .idle
        finishLoading()
    }

    // A cancelled or timed-out search returns nothing and leaves `phase` alone.
    func load(titled title: String,
              rankedBy intent: SearchIntent? = nil,
              summary: String? = nil,
              _ fetch: (SearchPipeline, @escaping @MainActor (SearchProgress) -> Void) async throws -> [Recommendation]) async -> [Recommendation] {
        let id = finishLoading()
        self.title = title
        rankedBy = intent
        self.summary = summary
        phase = .loading(status: "Searching…", found: [])
        watchdog = Task { [weak self, slowAfter, timeoutAfter] in
            try? await Task.sleep(for: slowAfter)
            guard !Task.isCancelled else { return }
            self?.isSlow = true
            try? await Task.sleep(for: timeoutAfter - slowAfter)
            guard !Task.isCancelled else { return }
            self?.timeOut(id)
        }

        do {
            let found = try await fetch(pipeline) { [weak self] progress in
                guard let self, self.loadID == id else { return }
                self.phase = .loading(status: progress.status, found: progress.found)
                self.waitsOnNetwork = progress.waitsOnNetwork
            }
            try Task.checkCancellation()
            guard loadID == id else { return [] }
            finishLoading()
            phase = .loaded(found)
            return found
        } catch {
            guard loadID == id, !Task.isCancelled else { return [] }
            finishLoading()
            phase = .failed(error.userMessage)
            return []
        }
    }

    private func timeOut(_ id: Int) {
        guard loadID == id else { return }
        finishLoading()
        phase = .failed("This is taking too long. Check your connection and try again.")
    }

    // Ranked in score order with a reason line, or left alone when the search isn't ranked.
    private func ranked(_ found: [Recommendation]) -> [Recommendation] {
        guard let rankedBy else { return found }
        return ranking.rank(found, intent: rankedBy, settings: settings.settings, feedback: feedback.visits)
            .map { ranked in
                var recommendation = ranked.recommendation
                recommendation.reason = ranked.reason   // the AI judge's, when it says the place fits
                return recommendation
            }
    }

    // Any result still on its way from an older search will be ignored.
    @discardableResult
    private func finishLoading() -> Int {
        watchdog?.cancel()
        isSlow = false
        waitsOnNetwork = true
        loadID += 1
        return loadID
    }
}

#if DEBUG
extension SearchViewModel {
    // Lets previews show results without a network search.
    func preview(_ recommendations: [Recommendation], titled title: String, rankedBy intent: SearchIntent? = nil,
                 summary: String? = nil) {
        self.title = title
        rankedBy = intent
        self.summary = summary
        phase = .loaded(recommendations)
    }
}
#endif

//
//  SearchViewModel.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/23/26.
//

import MapKit
import Observation

// Runs searches and holds their results. Where the sheet goes and what the camera shows stay in MapHomeViewModel.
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
    private(set) var phase: Phase = .idle
    private(set) var isSlow = false

    // How long before the screen admits it's slow, then gives up.
    var slowAfter: Duration = .seconds(5)
    var timeoutAfter: Duration = .seconds(30)

    private let completer = SearchCompleter()
    private let service = RecommendationService()
    private var loadID = 0    // only the newest search may change `phase`
    private var watchdog: Task<Void, Never>?

    var suggestions: [MKLocalSearchCompletion] {
        completer.suggestions
    }

    var suggestionsDidFail: Bool {
        completer.didFail
    }

    // Finished results, or whatever a long search has found so far.
    var results: [Recommendation] {
        switch phase {
        case .loaded(let found), .loading(_, let found): found
        case .idle, .failed: []
        }
    }

    func run(_ intent: SearchIntent,
             titled title: String,
             route: RouteGeometry?,
             from location: CLLocationCoordinate2D?) async -> [Recommendation] {
        await load(titled: title) { service, onProgress in
            try await service.recommendations(for: intent, route: route, from: location, onProgress: onProgress)
        }
    }

    func run(_ suggestion: MKLocalSearchCompletion) async -> [Recommendation] {
        await load(titled: suggestion.title) { service, _ in
            try await service.recommendations(for: suggestion)
        }
    }

    func clear() {
        query = ""
        title = ""
        phase = .idle
        finishLoading()
    }

    // A cancelled or timed-out search returns nothing and leaves `phase` alone.
    func load(titled title: String,
              _ fetch: (RecommendationService, @escaping @MainActor (SearchProgress) -> Void) async throws -> [Recommendation]) async -> [Recommendation] {
        let id = finishLoading()
        self.title = title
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
            let found = try await fetch(service) { [weak self] progress in
                guard let self, self.loadID == id else { return }
                self.phase = .loading(status: progress.status, found: progress.found)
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

    // Any result still on its way from an older search will be ignored.
    @discardableResult
    private func finishLoading() -> Int {
        watchdog?.cancel()
        isSlow = false
        loadID += 1
        return loadID
    }
}

#if DEBUG
extension SearchViewModel {
    // Lets previews show results without a network search.
    func preview(_ recommendations: [Recommendation], titled title: String) {
        self.title = title
        phase = .loaded(recommendations)
    }
}
#endif

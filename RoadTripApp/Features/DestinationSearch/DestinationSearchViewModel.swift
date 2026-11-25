//
//  DestinationSearchViewModel.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/12/26.
//

import Foundation
import MapKit
import Observation

@MainActor
@Observable
final class DestinationSearchViewModel {
    var query = "" {
        didSet {
            completer.update(query: query, in: region)
            choices = []
            errorMessage = nil
        }
    }
    private(set) var errorMessage: String?
    // The suggestion being looked up, or the one that failed, so it can be retried.
    private(set) var resolving: MKLocalSearchCompletion?
    private(set) var failed: MKLocalSearchCompletion?
    // Places that matched one suggestion, e.g. every nearby "Chick-fil-A". The user picks one.
    private(set) var choices: [Place] = []

    private let region: MKCoordinateRegion?
    private let completer = SearchCompleter()
    private let placeSearch = PlaceSearchService()
    let speech = SpeechRecognizer()

    // Suggestions favor this area, usually the visible map.
    init(region: MKCoordinateRegion?) {
        self.region = region
    }

    var suggestions: [MKLocalSearchCompletion] {
        completer.suggestions
    }

    var suggestionsDidFail: Bool {
        completer.didFail
    }

    // Mic button: start listening, or stop if already listening.
    func toggleListening() async {
        if speech.isListening {
            speech.stop()
        } else {
            await speech.start { [weak self] text in self?.heard(text) }
        }
    }

    // Spoken words go in the search field, so suggestions fill in while the user talks.
    func heard(_ text: String) {
        query = text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // Turns a suggestion into a place. If several match, fills `choices` and returns nil.
    func resolve(_ suggestion: MKLocalSearchCompletion) async -> Place? {
        guard resolving == nil else { return nil }
        resolving = suggestion
        failed = nil
        errorMessage = nil
        defer { resolving = nil }
        do {
            let places = try await placeSearch.search(for: suggestion).map { Place(mapItem: $0) }
            if places.count == 1 { return places[0] }
            if places.isEmpty {
                errorMessage = "Couldn't find that place."
            }
            choices = places
            return nil
        } catch {
            failed = suggestion
            errorMessage = error.userMessage
            return nil
        }
    }
}

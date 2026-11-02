//
//  SearchCompleter.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/7/26.
//

import MapKit
import Observation

@MainActor
@Observable
final class SearchCompleter: NSObject {
    private let completer = MKLocalSearchCompleter()

    var suggestions: [MKLocalSearchCompletion] = []
    private(set) var didFail = false

    override init() {
        super.init()
        completer.delegate = self
        // .query adds suggestions like "Chick-fil-A" that match many places.
        completer.resultTypes = [.pointOfInterest, .address, .query]
    }

    func update(query: String, in region: MKCoordinateRegion?) {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else {
            completer.cancel()
            suggestions = []
            didFail = false
            return
        }
        if let region {
            completer.region = region
        }
        completer.queryFragment = query
    }
}

extension SearchCompleter: MKLocalSearchCompleterDelegate {
    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        let results = completer.results
        Task { @MainActor in
            suggestions = results
            didFail = false
        }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        // "Nothing matches yet" and "typing too fast" come through here too, and aren't failures.
        let code = (error as? MKError)?.code
        let isRealFailure = code != .placemarkNotFound && code != .loadingThrottled
        Task { @MainActor in
            suggestions = []
            didFail = isRealFailure
        }
    }
}

//
//  MapHomeViewModel.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/23/26.
//

import MapKit
import Observation
import SwiftUI

extension PresentationDetent {
    // Just tall enough for the search bar.
    static let peek = Self.height(90)
}

// Shared by the map and its bottom sheet: the camera, how tall the sheet is, and what it's showing.
@MainActor
@Observable
final class MapHomeViewModel {
    enum Route: Hashable {
        case results
        case place(Place.ID)
        case tripPlanner
    }

    var cameraPosition: MapCameraPosition = .userLocation(fallback: .automatic)
    var detent: PresentationDetent = .peek
    var path: [Route] = [] {
        didSet {
            // Leaving search clears its pins, like Apple Maps.
            if !path.contains(.results) { results = [] }
        }
    }

    var query = ""
    private(set) var resultsTitle = ""
    private(set) var results: [Recommendation] = []

    // The highlighted pin is whichever place the sheet is showing.
    var mapSelection: Place.ID? {
        get {
            if case .place(let id) = path.last { id } else { nil }
        }
        set {
            guard let newValue, newValue != mapSelection else { return }
            if case .place = path.last { path.removeLast() }
            path.append(.place(newValue))
            if detent == .peek { detent = .medium }
        }
    }

    func recommendation(for id: Place.ID) -> Recommendation? {
        results.first { $0.id == id }
    }

    // TODO: search MapKit instead of the samples.
    func search(_ category: PlaceCategory) {
        showResults(titled: category.displayName,
                    Recommendation.samples.filter { $0.place.category == category })
    }

    func submitQuery() {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        showResults(titled: text,
                    Recommendation.samples.filter { $0.place.name.localizedCaseInsensitiveContains(text) })
    }

    // Back to the map with the route in view.
    func startTrip() {
        path = []
        detent = .peek
        cameraPosition = .automatic
    }

    func frameRoute(_ legs: [MKRoute]) {
        frame(legs.map(\.polyline.boundingMapRect).reduce(MKMapRect.null) { $0.union($1) })
    }

    private func showResults(titled title: String, _ found: [Recommendation]) {
        resultsTitle = title
        results = found
        path = [.results]
        detent = .medium
        frame(found
            .map { MKMapRect(origin: MKMapPoint($0.place.coordinate), size: MKMapSize(width: 1, height: 1)) }
            .reduce(MKMapRect.null) { $0.union($1) })
    }

    // Fits the rect in the top half of the screen, above the half-height sheet.
    private func frame(_ rect: MKMapRect) {
        guard !rect.isNull else { return }

        let padded = rect.insetBy(dx: -(rect.width * 0.2 + 2_000), dy: -(rect.height * 0.2 + 2_000))
        // Map y grows southward, so doubling the height adds empty space below the pins.
        cameraPosition = .rect(MKMapRect(x: padded.minX, y: padded.minY,
                                         width: padded.width, height: padded.height * 2))
    }
}

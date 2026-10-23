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

    let search = SearchViewModel()

    var cameraPosition: MapCameraPosition = .userLocation(fallback: .automatic)
    var detent: PresentationDetent = .peek
    var path: [Route] = [] {
        didSet {
            // Back at the sheet's first screen: clear the search and its pins, like Apple Maps.
            if path.isEmpty { clearSearch() }
        }
    }

    private var searchTask: Task<Void, Never>?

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
        search.results.first { $0.id == id }
    }

    func searchCategory(_ category: PlaceCategory) {
        let intent = SearchIntent(query: category.searchQuery, category: category,
                                  scope: nearbyScope, preferences: [])
        showResults { await $0.run(intent, titled: category.displayName) }
    }

    func submitQuery() {
        let text = search.query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        let intent = SearchIntent(query: text, category: nil, scope: nearbyScope, preferences: [])
        showResults { await $0.run(intent, titled: text) }
    }

    // An address goes straight to its detail; "Chick-fil-A" lists every nearby one.
    func select(_ suggestion: MKLocalSearchCompletion) {
        searchTask?.cancel()
        searchTask = Task {
            let found = await search.run(suggestion)
            guard !Task.isCancelled else { return }
            if found.count == 1, let place = found.first?.place {
                path = [.place(place.id)]
            } else {
                path = [.results]
            }
            detent = .medium
            frame(found)
        }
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

    // The visible map, or the whole world before the map has reported where it is.
    private var nearbyScope: SearchScope {
        .near(search.region ?? MKCoordinateRegion(.world))
    }

    private func showResults(_ load: @escaping (SearchViewModel) async -> [Recommendation]) {
        searchTask?.cancel()
        path = [.results]
        detent = .medium
        searchTask = Task {
            let found = await load(search)
            guard !Task.isCancelled else { return }
            frame(found)
        }
    }

    private func clearSearch() {
        searchTask?.cancel()
        search.clear()
    }

    private func frame(_ found: [Recommendation]) {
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

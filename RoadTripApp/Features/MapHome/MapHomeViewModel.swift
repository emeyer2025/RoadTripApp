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
    private var repeatLastSearch: (() -> Void)?
    private let tripSession: TripSession
    private let locationManager: LocationManager
    private let settings: SettingsStore

    init(tripSession: TripSession, locationManager: LocationManager, settings: SettingsStore) {
        self.tripSession = tripSession
        self.locationManager = locationManager
        self.settings = settings
    }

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
                                  scope: searchScope, preferences: [])
        showResults(intent, titled: category.displayName)
    }

    func submitQuery() {
        let text = search.query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        let intent = SearchIntent(query: text, category: nil, scope: searchScope, preferences: [])
        showResults(intent, titled: text)
    }

    // An address goes straight to its detail; "Chick-fil-A" lists every nearby one.
    func select(_ suggestion: MKLocalSearchCompletion) {
        repeatLastSearch = { [weak self] in self?.select(suggestion) }
        searchTask?.cancel()
        path = [.results]
        detent = .medium
        searchTask = Task {
            let found = await search.run(suggestion)
            guard !Task.isCancelled else { return }
            if found.count == 1, let place = found.first?.place {
                path = [.place(place.id)]
            }
            frame(found)
        }
    }

    func retrySearch() {
        repeatLastSearch?()
    }

    // Puts a saved trip back in the planner, ready to drive or edit.
    func open(_ trip: Trip) {
        tripSession.load(trip)
        path.append(.tripPlanner)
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

    // Along the route when there is one. Otherwise the visible map,
    // or the whole world before the map has reported where it is.
    private var searchScope: SearchScope {
        if tripSession.isRouteCurrent {
            .alongRoute(maxDetourMinutes: settings.settings.defaultMaxDetourMinutes,
                        avoidTolls: settings.settings.avoidTolls)
        } else {
            .near(search.region ?? MKCoordinateRegion(.world))
        }
    }

    private func showResults(_ intent: SearchIntent, titled title: String) {
        repeatLastSearch = { [weak self] in self?.showResults(intent, titled: title) }
        let route = tripSession.isRouteCurrent ? RouteGeometry(polylines: tripSession.legs.map(\.polyline)) : nil
        let location = locationManager.currentLocation

        searchTask?.cancel()
        path = [.results]
        detent = .medium
        searchTask = Task {
            let found = await search.run(intent, titled: title, route: route, from: location)
            guard !Task.isCancelled else { return }
            frame(found)
        }
    }

    private func clearSearch() {
        searchTask?.cancel()
        repeatLastSearch = nil
        search.clear()
    }

    private func frame(_ found: [Recommendation]) {
        frame(found
            .map { MKMapRect(origin: MKMapPoint($0.place.coordinate), size: MKMapSize(width: 1, height: 1)) }
            .reduce(MKMapRect.null) { $0.union($1) })
    }

    // Fits the rect, with a margin, into the part of the map the sheet doesn't cover.
    private func frame(_ rect: MKMapRect) {
        guard !rect.isNull else { return }
        cameraPosition = .rect(rect.insetBy(dx: -(rect.width * 0.1 + 1_000), dy: -(rect.height * 0.1 + 1_000)))
    }
}

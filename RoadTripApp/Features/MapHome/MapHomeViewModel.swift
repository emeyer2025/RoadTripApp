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
    // The search bar and one row under it: Your Trip when there's a trip, otherwise the chips.
    static let peek = Self.height(MapHomeViewModel.peekHeight)
}

// Shared by the map and its bottom sheet: the camera, how tall the sheet is, and what it's showing.
@MainActor
@Observable
final class MapHomeViewModel {
    enum Route: Hashable {
        case results
        case place(Place)          // the place itself, so the screen keeps working if it's unsaved
        case tripPlanner
    }

    static let peekHeight: CGFloat = 170

    let search: SearchViewModel
    // Ask search needs Apple Intelligence. Settable so previews and tests can show it either way.
    var canAsk = AskService.isAvailable
    static let sampleAsks = ["Food stop on the way", "Fun dinner for a group"]

    var cameraPosition: MapCameraPosition = .userLocation(fallback: .automatic)
    var detent: PresentationDetent = .peek
    var path: [Route] = [] {
        didSet {
            // Back at the sheet's first screen: clear the search and its pins, like Apple Maps.
            guard path.isEmpty else { return }
            clearSearch()
            // The app moved the map off the route, so Back brings the trip into view again.
            // Not after a pin tap: then the map is where you moved it yourself.
            if movedMapOffRoute, tripSession.isRouteCurrent { frameRoute(tripSession.legs) }
            movedMapOffRoute = false
        }
    }

    // Set when the app frames places (results, or a saved or visited place) instead of the route.
    private var movedMapOffRoute = false

    private var searchTask: Task<Void, Never>?
    private var repeatLastSearch: (() -> Void)?
    private let tripSession: TripSession
    private let locationManager: LocationManager
    private let settings: SettingsStore
    private let savedPlaces: SavedPlacesStore

    init(tripSession: TripSession, locationManager: LocationManager,
         settings: SettingsStore, savedPlaces: SavedPlacesStore, feedback: FeedbackStore) {
        search = SearchViewModel(settings: settings, feedback: feedback)
        self.tripSession = tripSession
        self.locationManager = locationManager
        self.settings = settings
        self.savedPlaces = savedPlaces
        // A trip to resume should be seen, so the sheet starts partway up instead of at the search bar.
        if !tripSession.resumableItems.isEmpty { detent = .medium }
    }

    // The highlighted pin is whichever place the sheet is showing.
    var mapSelection: Place.ID? {
        get {
            if case .place(let place) = path.last { place.id } else { nil }
        }
        set {
            guard let newValue, newValue != mapSelection, let place = place(for: newValue) else { return }
            // Swap in place: removing first would empty the path for a moment and clear the search.
            if case .place = path.last {
                path[path.count - 1] = .place(place)
            } else {
                path.append(.place(place))
            }
            if detent == .peek { detent = .medium }
        }
    }

    // Saved places get their own pins, except ones the search or the trip already shows.
    var savedPlacesOnMap: [SavedPlace] {
        let shown = Set(search.results.map(\.id)).union(tripSession.items.compactMap(\.place?.id))
        return savedPlaces.places.filter { !shown.contains($0.id) }
    }

    // The search result when there is one, so the detail shows its detour; otherwise just the place.
    // `found` too, so a place you just gave a thumbs down (and ranking removed) keeps its detour.
    func recommendation(for place: Place) -> Recommendation {
        search.results.first { $0.id == place.id }
            ?? search.found.first { $0.id == place.id }
            ?? Recommendation(place: place)
    }

    // The search's must-haves, but only for a place that came from it.
    func mustHaves(for place: Place) -> [MustHave] {
        search.found.contains { $0.id == place.id } ? search.mustHaves : []
    }

    // Opens a place that isn't a search result, like a saved or visited place.
    func show(_ place: Place) {
        isShowingSettings = false   // a visited place tapped in Settings shows on the map
        path = [.place(place)]
        detent = .medium
        frame([place])
    }

    func searchCategory(_ category: PlaceCategory) {
        let intent = SearchIntent(query: category.searchQuery, category: category,
                                  scope: searchScope, preferences: [])
        // A chip is a one-tap ask ("food on the way"), so it uses your preferences.
        showResults(intent, titled: category.displayName, ranked: true)
    }

    func submitQuery() {
        let text = search.query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        // A sentence is an ask: as plain text, MapKit matches stray words anywhere
        // ("fun dinner for a group" found an airport in Tuvalu).
        if canAsk, Self.readsLikeAsk(text) {
            ask(text)
            return
        }
        let intent = SearchIntent(query: text, category: nil, scope: searchScope, preferences: [])
        // A name or a few words is a plain search, like Apple Maps: MapKit's order, nothing hidden.
        showResults(intent, titled: text, ranked: false)
    }

    // 3+ words. Split on spaces, not RankingService.words: "Chick-fil-A" is one name, not three words.
    static func readsLikeAsk(_ text: String) -> Bool {
        text.split(whereSeparator: \.isWhitespace).count >= 3
    }

    // MapKit's suggestions for a sentence come from anywhere in the world, so only the Ask row shows.
    var showsSuggestions: Bool {
        !(canAsk && Self.readsLikeAsk(search.query))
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
                path = [.place(place)]
            }
            frame(found.map(\.place))
        }
    }

    // The "Ask" row while typing: from two words, so a single name like "Starbucks" just searches.
    var askableQuery: String? {
        let text = search.query.trimmingCharacters(in: .whitespacesAndNewlines)
        return canAsk && RankingService.words(text).count >= 2 ? text : nil
    }

    // A plain-language ask, ranked with your preferences and read by the on-device model.
    func ask(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canAsk, !text.isEmpty else { return }
        repeatLastSearch = { [weak self] in self?.ask(text) }
        let scope = AskParser.wantsNearby(text) ? nearbyScope : searchScope
        startSearch { search, route, location in
            await search.ask(text, scope: scope, route: route, from: location)
        }
    }

    func retrySearch() {
        repeatLastSearch?()
    }

    // MARK: - Settings

    // The Settings sheet from the profile button. Kept here, not in the view, so show(_:) can close it
    // when you tap a place in Visited Places, which lives in Settings.
    var isShowingSettings = false

    func openSettings() {
        isShowingSettings = true
    }

    // MARK: - Trip planning. Every change to `path` and `detent` for the planner happens here.

    // The "Plan a Trip" button: the planner, at least partway up so the list shows.
    func openPlanner() {
        path.append(.tripPlanner)
        if detent == .peek { detent = .medium }
    }

    // The Resume Trip row.
    func resumeTrip() {
        tripSession.resumeTrip()
        openPlanner()
    }

    // Typing needs the full sheet so suggestions aren't hidden behind the keyboard.
    // An ask may follow, so the model starts loading now: a cold first ask dropped the mood words.
    func searchFieldFocused() {
        detent = .large
        if canAsk, #available(iOS 26, *) { AskService.prewarm() }
    }

    // Directions on a place: a new trip from Current Location to it, like Apple Maps.
    func planTrip(to place: Place) {
        tripSession.newTrip(to: place)
        showPlanner()
    }

    // Add to Trip on a place. A result from an along-route search knows where it sits on the route,
    // so it goes into that leg; anything else goes just before the final destination.
    // A place already in the trip (opened from its pin) just shows the planner instead of being added twice.
    // The planner's Add Destination doesn't come through here, so a round trip home still works.
    func addToTrip(_ recommendation: Recommendation) {
        if !tripSession.contains(recommendation.id) {
            tripSession.insertStop(recommendation.place,
                                   distanceAlongRoute: recommendation.routeFit?.distanceAlongRoute)
        }
        showPlanner()
    }

    // The planner on its own, so Back goes home. The search is cleared too:
    // the route just changed, so its detour times are out of date.
    private func showPlanner() {
        clearSearch()
        path = [.tripPlanner]
        detent = .medium
    }

    // The view opens Apple Maps; leave our map ready for when the user comes back.
    func startTrip() -> URL? {
        guard tripSession.canStartTrip,
              let url = AppleMapsLink.directions(items: tripSession.items, avoidTolls: tripSession.avoidTolls)
        else { return nil }
        path = []
        detent = .peek
        // Just the route. `.automatic` fits every pin on the map, and a saved place
        // in another state zooms out so far the route can't be seen.
        frameRoute(tripSession.legs)
        return url
    }

    // Go on the Your Trip card. Shown only for a trip from where you are, since a chosen start
    // can't be driven from here (the planner says why); the view disables it until `canStartTrip`.
    var offersGo: Bool {
        tripSession.hasTrip && tripSession.startsAtCurrentLocation
    }

    // A place tapped in the planner opens over it, so Back returns to the planner.
    func showTripPlace(_ place: Place) {
        path.append(.place(place))
    }

    // Under "Your Trip to …" on Search Home: "18 min · 7.8 mi", plus the stops when there are any.
    var tripSummary: String? {
        guard tripSession.hasTrip else { return nil }
        if tripSession.routeErrorMessage != nil { return "No route yet" }
        guard tripSession.isRouteCurrent else { return "Finding route…" }
        var parts = [Formatters.travelTime(tripSession.totalTravelTime),
                     Formatters.distance(tripSession.totalDistance)]
        let stops = tripSession.items.count - 2
        if stops > 0 { parts.append(stops == 1 ? "1 stop" : "\(stops) stops") }
        return parts.joined(separator: " · ")
    }

    // End on the Your Trip card: no trip, no route line, and the map back on you. Like Apple Maps' End Route.
    func endTrip() {
        tripSession.clear()
        cameraPosition = homeCamera
    }

    // Where the map rests with no trip: on you. With location access off there's no "you",
    // so it shows the area around your saved places; `.automatic` zoomed to street level on a lone pin.
    var homeCamera: MapCameraPosition {
        guard locationManager.isDenied else { return .userLocation(fallback: .automatic) }
        let rect = mapRect(around: savedPlaces.places.map(\.place))
        guard !rect.isNull else { return .automatic }
        return framed(widened(rect, toMeters: Self.minHomeWidth)) ?? .automatic
    }

    // About 30 miles across, so one saved place shows its town and the roads around it.
    static let minHomeWidth: CLLocationDistance = 50_000

    // At launch once saved places load, and when location access is turned off. Only on the home
    // screen with no route: a route frames itself, and a search shouldn't lose its view.
    func showHomeIfLocationDenied() {
        guard locationManager.isDenied, path.isEmpty, !tripSession.isRouteCurrent else { return }
        cameraPosition = homeCamera
    }

    func frameRoute(_ legs: [MKRoute]) {
        frame(legs.map(\.polyline.boundingMapRect).reduce(MKMapRect.null) { $0.union($1) })
    }

    // Along the route when there is one. Otherwise the visible map, then around you before the map
    // has reported where it is, then the whole world when neither is known.
    private var searchScope: SearchScope {
        if tripSession.isRouteCurrent {
            .alongRoute(maxDetourMinutes: settings.settings.defaultMaxDetourMinutes,
                        avoidTolls: settings.settings.avoidTolls)
        } else {
            .near(search.region ?? aroundYou ?? MKCoordinateRegion(.world))
        }
    }

    // An ask for "near me": around you, or the visible map when your location isn't known.
    private var nearbyScope: SearchScope {
        .near(aroundYou ?? search.region ?? MKCoordinateRegion(.world))
    }

    // About 5 miles around you.
    private var aroundYou: MKCoordinateRegion? {
        locationManager.currentLocation.map {
            MKCoordinateRegion(center: $0, latitudinalMeters: 8_000, longitudinalMeters: 8_000)
        }
    }

    private func showResults(_ intent: SearchIntent, titled title: String, ranked: Bool) {
        repeatLastSearch = { [weak self] in self?.showResults(intent, titled: title, ranked: ranked) }
        startSearch { search, route, location in
            await search.run(intent, titled: title, ranked: ranked, route: route, from: location)
        }
    }

    // Every search from the sheet. The route when it's current; your location when the trip starts
    // there (a trip from somewhere else is searched from its own start, since you aren't on it yet).
    private func startSearch(_ run: @escaping (SearchViewModel, RouteGeometry?, CLLocationCoordinate2D?) async -> [Recommendation]) {
        let route = tripSession.isRouteCurrent ? RouteGeometry(polylines: tripSession.legs.map(\.polyline)) : nil
        let location = tripSession.startsAtCurrentLocation ? locationManager.currentLocation : nil
        searchTask?.cancel()
        path = [.results]
        detent = .medium
        searchTask = Task {
            _ = await run(search, route, location)
            guard !Task.isCancelled else { return }
            // The pins on the map, not everything found: ranking can remove some (closed, thumbs down).
            frame(search.results.map(\.place))
        }
    }

    private func clearSearch() {
        searchTask?.cancel()
        repeatLastSearch = nil
        search.clear()
    }

    // Whatever a tapped pin can be: a search result, a place in the trip, or a saved place.
    private func place(for id: Place.ID) -> Place? {
        search.results.first { $0.id == id }?.place
            ?? tripSession.items.lazy.compactMap(\.place).first { $0.id == id }
            ?? savedPlaces.places.first { $0.id == id }?.place
    }

    // Every move to places goes through here, so the path's didSet knows to bring the route back.
    private func frame(_ places: [Place]) {
        let rect = mapRect(around: places)
        if !rect.isNull { movedMapOffRoute = true }
        frame(rect)
    }

    private func mapRect(around places: [Place]) -> MKMapRect {
        places
            .map { MKMapRect(origin: MKMapPoint($0.coordinate), size: MKMapSize(width: 1, height: 1)) }
            .reduce(MKMapRect.null) { $0.union($1) }
    }

    // Grows a rect around its center until it's at least `meters` wide and tall.
    private func widened(_ rect: MKMapRect, toMeters meters: CLLocationDistance) -> MKMapRect {
        let minSize = MKMapPointsPerMeterAtLatitude(MKMapPoint(x: rect.midX, y: rect.midY).coordinate.latitude) * meters
        return rect.insetBy(dx: -max(0, (minSize - rect.width) / 2), dy: -max(0, (minSize - rect.height) / 2))
    }

    // Fits the rect, with a margin, into the part of the map the sheet doesn't cover.
    private func frame(_ rect: MKMapRect) {
        if let position = framed(rect) { cameraPosition = position }
    }

    private func framed(_ rect: MKMapRect) -> MapCameraPosition? {
        guard !rect.isNull else { return nil }
        return .rect(rect.insetBy(dx: -(rect.width * 0.1 + 1_000), dy: -(rect.height * 0.1 + 1_000)))
    }
}

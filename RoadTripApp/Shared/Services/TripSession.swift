//
//  TripSession.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/17/26.
//

import MapKit
import Observation
import SwiftUI

// The trip being planned or driven. Shared by the planner and the map.
//
// A trip is one ordered list: the first item is the starting point, the last is the final
// destination, and the ones in between are stops. A plain A-to-B trip is just two items.
@MainActor
@Observable
final class TripSession {
    // Never empty. A new trip is just the starting point, waiting for a destination.
    private(set) var items: [TripItem] = [TripItem(.currentLocation)] {
        didSet {
            scheduleRouteUpdate()
            save()
        }
    }

    // The trip from before the app closed. Offered, not loaded, so an old trip
    // never takes over the map on its own. Like Apple Maps.
    private var resumableTrip: StoredTrip?
    private let file: LocalFile<StoredTrip>

    var avoidTolls = false {
        didSet {
            guard avoidTolls != oldValue else { return }
            routedIDs = []
            scheduleRouteUpdate()
        }
    }
    // One leg per pair of neighboring items: legs[i] goes from items[i] to items[i + 1].
    private(set) var legs: [MKRoute] = []
    private(set) var routeErrorMessage: String?

    // The item order that `legs` was calculated for, starting point included,
    // so changing only the start routes again.
    private var routedIDs: [TripItem.ID] = []
    // Legs already calculated, by their two ends. MKDirections is rate-limited, so
    // reordering or deleting one item shouldn't calculate every leg again.
    private var legCache: [LegKey: MKRoute] = [:]

    typealias LegRouter = @MainActor (CLLocationCoordinate2D, CLLocationCoordinate2D, Bool) async throws -> MKRoute
    private let routeLeg: LegRouter
    private let routeDelay: Duration

    private let locationManager: LocationManager
    private var routeTask: Task<Void, Never>?
    private var isWaitingForLocation = false

    // Tests pass their own `routeLeg` so they never call MKDirections, and a shorter `routeDelay`.
    init(locationManager: LocationManager,
         directory: URL = .applicationSupportDirectory,
         routeDelay: Duration = .milliseconds(400),
         routeLeg: LegRouter? = nil) {
        self.locationManager = locationManager
        self.routeDelay = routeDelay
        self.routeLeg = routeLeg ?? { from, to, avoidTolls in
            try await RouteService().route(from: from, to: to, avoidTolls: avoidTolls)
        }
        file = LocalFile(name: "current-trip", directory: directory)
        locationManager.onLocationUpdate = { [weak self] _ in
            self?.locationDidUpdate()
        }
        if let trip = file.read(), trip.items.count >= 2 {
            resumableTrip = trip
        }
    }

    // MARK: - Reading the trip

    // There's somewhere to go: a starting point and at least one destination.
    var hasTrip: Bool { items.count >= 2 }

    var startsAtCurrentLocation: Bool { items.first?.isCurrentLocation ?? true }

    // Whether a place is already one of the trip's items: a place start, a stop, or the destination.
    func contains(_ id: Place.ID) -> Bool {
        items.contains { $0.place?.id == id }
    }

    // Routing needs a GPS fix only when Current Location is one of the items.
    var needsLocation: Bool { hasTrip && items.contains(where: \.isCurrentLocation) }

    // Start Trip only makes sense from where you are, on a route that finished without errors.
    var canStartTrip: Bool {
        hasTrip && startsAtCurrentLocation && isRouteCurrent && routeErrorMessage == nil
    }

    var isRouteCurrent: Bool {
        hasTrip && legs.count == items.count - 1 && routedIDs == items.map(\.id)
    }

    var totalTravelTime: TimeInterval { legs.reduce(0) { $0 + $1.expectedTravelTime } }
    var totalDistance: CLLocationDistance { legs.reduce(0) { $0 + $1.distance } }

    // The drive time to the item at `index`, from the one before it. Nil for the starting point.
    func legTravelTime(to index: Int) -> TimeInterval? {
        guard isRouteCurrent, index >= 1, index - 1 < legs.count else { return nil }
        return legs[index - 1].expectedTravelTime
    }

    // MARK: - Changing the trip

    // A new final destination.
    func add(_ place: Place) {
        items.append(TripItem(.place(place)))
    }

    // A stop along the way. `distanceAlongRoute` is where an along-route search found it, in meters
    // from the route's start; the stop goes into that leg. Without it, it goes just before the final destination.
    func insertStop(_ place: Place, distanceAlongRoute: CLLocationDistance? = nil) {
        guard hasTrip else {
            add(place)
            return
        }
        var index = items.count - 1
        if let distanceAlongRoute, isRouteCurrent {
            let lengths = legs.map { RouteGeometry(polylines: [$0.polyline]).length }
            index = Self.leg(containing: distanceAlongRoute, legLengths: lengths) + 1
        }
        items.insert(TripItem(.place(place)), at: index)
    }

    // Which leg a point `distance` meters from the route's start falls in. Past the end counts as the last leg.
    static func leg(containing distance: CLLocationDistance, legLengths: [CLLocationDistance]) -> Int {
        var end: CLLocationDistance = 0
        for (index, length) in legLengths.enumerated() {
            end += length
            if distance <= end { return index }
        }
        return max(legLengths.count - 1, 0)
    }

    // Starts over with a trip from Current Location to `place`, like Directions in Apple Maps.
    func newTrip(to place: Place) {
        items = [TripItem(.currentLocation), TripItem(.place(place))]
    }

    func setStart(_ kind: TripItem.Kind) {
        items[0] = TripItem(kind)
    }

    func move(from source: IndexSet, to destination: Int) {
        items.move(fromOffsets: source, toOffset: destination)
    }

    // A trip with a destination always keeps at least two items. Deleting the start makes
    // the next item the new start.
    func remove(at offsets: IndexSet) {
        guard items.count - offsets.count >= 2 else { return }
        items.remove(atOffsets: offsets)
    }

    // Back to no trip at all.
    func clear() {
        items = [TripItem(.currentLocation)]
    }

    func retryRoute() {
        routeErrorMessage = nil
        scheduleRouteUpdate()
    }

    // MARK: - Resume

    // The old trip's items in order, start first, for the Resume Trip row. Empty when there's nothing to offer.
    var resumableItems: [TripItem] {
        resumableTrip?.items ?? []
    }

    // Setting `items` routes it again.
    func resumeTrip() {
        guard let trip = resumableTrip else { return }
        items = trip.items
    }

    // Writing the current trip over the file means the old one isn't offered next launch.
    func dismissResumableTrip() {
        save()
    }

    // MARK: - Routing

    // Lets tests wait for the route instead of sleeping.
    func routeUpdateFinished() async {
        await routeTask?.value
    }

    private func locationDidUpdate() {
        if isWaitingForLocation {
            isWaitingForLocation = false
            scheduleRouteUpdate()
        }
    }

    // Debounces quick reorders; a newer call cancels the older one.
    private func scheduleRouteUpdate() {
        routeTask?.cancel()
        routeTask = Task {
            try? await Task.sleep(for: routeDelay)
            guard !Task.isCancelled else { return }
            await updateRoute()
        }
    }

    // Routes each item to the next, one leg per pair.
    private func updateRoute() async {
        let trip = items
        let ids = trip.map(\.id)
        guard ids != routedIDs else { return }
        guard trip.count >= 2 else {
            legs = []
            routedIDs = []
            routeErrorMessage = nil
            isWaitingForLocation = false
            return
        }

        // Current Location is wherever the phone is right now. Moving later doesn't route again;
        // only changing the trip does, so driving around doesn't use up MKDirections requests.
        let here = locationManager.currentLocation
        let points = trip.compactMap { $0.place?.coordinate ?? here }
        guard points.count == trip.count else {
            isWaitingForLocation = true
            return
        }
        isWaitingForLocation = false

        routeErrorMessage = nil
        let avoidTolls = avoidTolls
        do {
            var newLegs: [MKRoute] = []
            for (from, to) in zip(points, points.dropFirst()) {
                try Task.checkCancellation()
                let key = LegKey(from: from, to: to, avoidTolls: avoidTolls)
                if let cached = legCache[key] {
                    newLegs.append(cached)
                } else {
                    let leg = try await routeLeg(from, to, avoidTolls)
                    legCache[key] = leg
                    newLegs.append(leg)
                }
            }
            try Task.checkCancellation()
            legs = newLegs
            routedIDs = ids
            // Keep only this route's legs so the cache can't grow forever.
            let keys = zip(points, points.dropFirst()).map { LegKey(from: $0, to: $1, avoidTolls: avoidTolls) }
            legCache = Dictionary(zip(keys, newLegs), uniquingKeysWith: { first, _ in first })
        } catch is CancellationError {
            // A newer order replaced this one; let that request win.
        } catch {
            routeErrorMessage = error.userMessage
        }
    }

    // Kept on the phone so the trip survives the app closing. Never sent to Supabase.
    private func save() {
        file.write(StoredTrip(items: items))
        resumableTrip = nil   // the file now holds this trip, so the old one is gone
    }
}

// A leg's two ends. CLLocationCoordinate2D isn't Hashable, so the numbers are kept instead.
private struct LegKey: Hashable {
    let fromLatitude: Double
    let fromLongitude: Double
    let toLatitude: Double
    let toLongitude: Double
    let avoidTolls: Bool

    init(from: CLLocationCoordinate2D, to: CLLocationCoordinate2D, avoidTolls: Bool) {
        fromLatitude = from.latitude
        fromLongitude = from.longitude
        toLatitude = to.latitude
        toLongitude = to.longitude
        self.avoidTolls = avoidTolls
    }
}

// What's kept on the phone: the items in order, start included. Routes are calculated again.
struct StoredTrip: Codable {
    var items: [TripItem]

    init(items: [TripItem]) {
        self.items = items
    }

    private enum CodingKeys: String, CodingKey {
        case items
        case waypoints, stops   // the format before November 12, 2026
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        if let items = try values.decodeIfPresent([TripItem].self, forKey: .items) {
            self.items = items
            return
        }
        // Old trips were destinations from Current Location, plus stops that weren't on the route.
        // The stops go before the final destination, where Add to Trip puts them now.
        let waypoints = try values.decode([Place].self, forKey: .waypoints)
        let stops = try values.decodeIfPresent([Place].self, forKey: .stops) ?? []
        let places: [Place] = Array(waypoints.dropLast()) + stops + Array(waypoints.suffix(1))
        items = [TripItem(.currentLocation)] + places.map { TripItem(.place($0)) }
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(items, forKey: .items)
    }
}

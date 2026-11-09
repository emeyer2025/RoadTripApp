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
@MainActor
@Observable
final class TripSession {
    var waypoints: [Waypoint] = [] {
        didSet {
            if waypoints.isEmpty {
                stops = []
            }
            scheduleRouteUpdate()
            save()
        }
    }
    private(set) var stops: [Place] = [] {   // gas, coffee, or food added along the way
        didSet { save() }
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
    private(set) var legs: [MKRoute] = []
    private(set) var routeErrorMessage: String?

    // The waypoint order that `legs` was calculated for.
    private var routedIDs: [Waypoint.ID] = []
    private let routeService = RouteService()

    private let locationManager: LocationManager
    private var routeTask: Task<Void, Never>?
    private var isWaitingForOrigin = false

    init(locationManager: LocationManager, directory: URL = .applicationSupportDirectory) {
        self.locationManager = locationManager
        file = LocalFile(name: "current-trip", directory: directory)
        locationManager.onLocationUpdate = { [weak self] _ in
            self?.locationDidUpdate()
        }
        if let trip = file.read(), !trip.waypoints.isEmpty {
            resumableTrip = trip
        }
    }

    // The old trip's destinations in order, for the Resume Trip row. Empty when there's nothing to offer.
    var resumableDestinations: [String] {
        resumableTrip?.waypoints.map(\.name) ?? []
    }

    // Setting `waypoints` routes it again.
    func resumeTrip() {
        guard let trip = resumableTrip else { return }
        waypoints = trip.waypoints.map(Waypoint.init(place:))
        stops = trip.stops
    }

    // Writing the current (empty) trip over the file means the old one isn't offered next launch.
    func dismissResumableTrip() {
        save()
    }

    var canStartTrip: Bool { !waypoints.isEmpty }

    var isRouteCurrent: Bool {
        !legs.isEmpty && routedIDs == waypoints.map(\.id)
    }

    var totalTravelTime: TimeInterval { legs.reduce(0) { $0 + $1.expectedTravelTime } }
    var totalDistance: CLLocationDistance { legs.reduce(0) { $0 + $1.distance } }

    func legTravelTime(to waypoint: Waypoint) -> TimeInterval? {
        guard isRouteCurrent,
              let index = waypoints.firstIndex(where: { $0.id == waypoint.id }) else { return nil }
        return legs[index].expectedTravelTime
    }

    func add(_ item: MKMapItem) {
        waypoints.append(Waypoint(mapItem: item))
    }

    func hasStop(_ place: Place) -> Bool {
        stops.contains { $0.id == place.id }
    }

    func toggleStop(_ place: Place) {
        if hasStop(place) {
            stops.removeAll { $0.id == place.id }
        } else {
            stops.append(place)
        }
    }

    func removeStops(at offsets: IndexSet) {
        stops.remove(atOffsets: offsets)
    }

    func retryRoute() {
        routeErrorMessage = nil
        scheduleRouteUpdate()
    }

    func move(from source: IndexSet, to destination: Int) {
        waypoints.move(fromOffsets: source, toOffset: destination)
    }

    func remove(at offsets: IndexSet) {
        waypoints.remove(atOffsets: offsets)
    }

    private func locationDidUpdate() {
        if isWaitingForOrigin {
            isWaitingForOrigin = false
            scheduleRouteUpdate()
        }
    }

    // Debounces quick reorders; a newer call cancels the older one.
    private func scheduleRouteUpdate() {
        routeTask?.cancel()
        routeTask = Task {
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            guard let origin = locationManager.currentLocation else {
                isWaitingForOrigin = true
                return
            }
            await updateRoute(from: origin)
        }
    }

    // Routes origin → each waypoint in order, one leg per pair.
    private func updateRoute(from origin: CLLocationCoordinate2D) async {
        let ids = waypoints.map(\.id)
        guard ids != routedIDs else { return }
        guard !waypoints.isEmpty else {
            legs = []
            routedIDs = []
            routeErrorMessage = nil
            return
        }

        routeErrorMessage = nil
        let points = [origin] + waypoints.map(\.coordinate)
        do {
            var newLegs: [MKRoute] = []
            for (from, to) in zip(points, points.dropFirst()) {
                try Task.checkCancellation()
                newLegs.append(try await routeService.route(from: from, to: to, avoidTolls: avoidTolls))
            }
            try Task.checkCancellation()
            legs = newLegs
            routedIDs = ids
        } catch is CancellationError {
            // A newer order replaced this one; let that request win.
        } catch {
            routeErrorMessage = error.userMessage
        }
    }

    // Kept on the phone so the trip survives the app closing. Never sent to Supabase.
    private func save() {
        file.write(StoredTrip(waypoints: waypoints.map(\.place), stops: stops))
        resumableTrip = nil   // the file now holds this trip, so the old one is gone
    }
}

// What's kept on the phone: just the places, in order. Routes are calculated again.
private struct StoredTrip: Codable {
    var waypoints: [Place]
    var stops: [Place]
}

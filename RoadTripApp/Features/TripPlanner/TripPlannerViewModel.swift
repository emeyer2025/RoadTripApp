//
//  TripPlannerViewModel.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/12/26.
//

import Foundation
import MapKit
import Observation

// Screen state and decisions for the planner. Trip data lives in TripSession.
@MainActor
@Observable
final class TripPlannerViewModel {
    var isShowingDestinationSearch = false
    var isShowingSaveTrip = false
    var tripName = ""
    private(set) var isSaving = false
    var saveMessage: String?

    private let tripRepository = TripRepository()

    enum RouteStatus {
        case hidden
        case failed(String)
        case ready(String)
        case locationDenied
        case waitingForLocation
        case calculating
    }

    func routeStatus(for trip: TripSession, hasLocation: Bool, isLocationDenied: Bool) -> RouteStatus {
        if trip.waypoints.isEmpty { return .hidden }
        if let message = trip.routeErrorMessage { return .failed(message) }
        if trip.isRouteCurrent {
            return .ready("Total: \(Formatters.travelTime(trip.totalTravelTime)) · \(Formatters.distance(trip.totalDistance))")
        }
        if isLocationDenied { return .locationDenied }
        return hasLocation ? .calculating : .waitingForLocation
    }

    func legTimeText(to waypoint: Waypoint, in trip: TripSession) -> String? {
        trip.legTravelTime(to: waypoint).map(Formatters.travelTime)
    }

    func saveTrip(from trip: TripSession) async {
        let name = tripName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, !trip.waypoints.isEmpty else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            let places = trip.waypoints.map { Place(mapItem: $0.mapItem) }
            try await tripRepository.saveTrip(name: name, destinations: places)
            saveMessage = "Saved \"\(name)\""
            tripName = ""
        } catch {
            saveMessage = "Couldn't save the trip."
        }
    }

    func addDestination(_ item: MKMapItem, to trip: TripSession) {
        trip.add(item)
        isShowingDestinationSearch = false
    }
}

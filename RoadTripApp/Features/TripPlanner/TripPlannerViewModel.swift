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
    private(set) var saveFailed = false
    private(set) var saveMessage: String?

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

    // Starts from the trip's name when it's already saved.
    func beginSaving(_ trip: TripSession) {
        tripName = trip.savedTrip?.name ?? ""
        isShowingSaveTrip = true
    }

    func saveTrip(from trip: TripSession) async {
        let name = tripName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, !trip.waypoints.isEmpty, !isSaving else { return }
        isSaving = true
        saveFailed = false
        saveMessage = nil
        defer { isSaving = false }
        do {
            let id = try await tripRepository.saveTrip(name: name,
                                                       destinations: trip.waypoints.map(\.place),
                                                       stops: trip.stops)
            if let previous = trip.savedTrip {
                try? await tripRepository.deleteTrip(id: previous.id)
            }
            trip.markSaved(id: id, name: name)
            saveMessage = "Saved \"\(name)\""
        } catch {
            saveFailed = true
            saveMessage = "Couldn't save the trip. \(error.userMessage)"
        }
    }

    func addDestination(_ item: MKMapItem, to trip: TripSession) {
        trip.add(item)
        isShowingDestinationSearch = false
    }
}

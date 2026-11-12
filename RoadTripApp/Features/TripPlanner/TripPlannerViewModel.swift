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

    enum RouteStatus {
        case hidden
        case failed(String)
        case ready(String)
        case locationDenied
        case waitingForLocation
        case calculating
    }

    func routeStatus(for trip: TripSession, hasLocation: Bool, isLocationDenied: Bool) -> RouteStatus {
        if !trip.hasTrip { return .hidden }
        if let message = trip.routeErrorMessage { return .failed(message) }
        if trip.isRouteCurrent {
            return .ready("Total: \(Formatters.travelTime(trip.totalTravelTime)) · \(Formatters.distance(trip.totalDistance))")
        }
        // A trip from a chosen place routes without GPS, so location problems don't matter to it.
        if trip.needsLocation {
            if isLocationDenied { return .locationDenied }
            if !hasLocation { return .waitingForLocation }
        }
        return .calculating
    }

    // The drive time from the row above. Nil for the starting point.
    func legTimeText(to index: Int, in trip: TripSession) -> String? {
        trip.legTravelTime(to: index).map(Formatters.travelTime)
    }

    func addDestination(_ item: MKMapItem, to trip: TripSession) {
        trip.add(Place(mapItem: item))
        isShowingDestinationSearch = false
    }
}

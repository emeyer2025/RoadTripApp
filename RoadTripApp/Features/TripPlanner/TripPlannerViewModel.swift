//
//  TripPlannerViewModel.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/12/26.
//

import Foundation
import Observation

// Screen state and decisions for the planner. Trip data lives in TripSession.
@MainActor
@Observable
final class TripPlannerViewModel {
    // Which place picker is open: the starting point (first row) or a new destination.
    enum PlacePicker: Identifiable {
        case start
        case destination

        var id: Self { self }
    }

    var picker: PlacePicker?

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

    // The first row is the start: an arrow for Current Location, a hollow circle for a place.
    // Every row after it is a pin.
    func icon(for item: TripItem, at index: Int) -> String {
        guard index == 0 else { return "mappin.circle.fill" }
        return item.isCurrentLocation ? "location.fill" : "circle"
    }

    // What tapping a row does. A place opens its details over the planner; Current Location
    // as the start has nothing to show, so it changes the start. A place start has a Change button instead.
    enum RowTap: Equatable {
        case open(Place)
        case changeStart
    }

    func tap(_ item: TripItem, at index: Int) -> RowTap? {
        if let place = item.place { return .open(place) }
        return index == 0 ? .changeStart : nil
    }

    // Shown under Start Trip when the route can be seen but not driven yet.
    func startTripHint(for trip: TripSession) -> String? {
        guard trip.hasTrip, !trip.startsAtCurrentLocation else { return nil }
        return "Set the starting point to Current Location to start this trip."
    }

    func addDestination(_ place: Place, to trip: TripSession) {
        trip.add(place)
        picker = nil
    }

    func chooseStart(_ start: TripItem.Kind, in trip: TripSession) {
        trip.setStart(start)
        picker = nil
    }
}

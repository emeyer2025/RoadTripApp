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
    var isShowingMap = false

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
            return .ready("Total: \(Self.travelTime(trip.totalTravelTime)) · \(Self.distance(trip.totalDistance))")
        }
        if isLocationDenied { return .locationDenied }
        return hasLocation ? .calculating : .waitingForLocation
    }

    func legTimeText(to waypoint: Waypoint, in trip: TripSession) -> String? {
        trip.legTravelTime(to: waypoint).map(Self.travelTime)
    }

    func addDestination(_ item: MKMapItem, to trip: TripSession) {
        trip.add(item)
        isShowingDestinationSearch = false
    }

    private static func travelTime(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }

    private static func distance(_ meters: CLLocationDistance) -> String {
        Measurement(value: meters, unit: UnitLength.meters)
            .formatted(.measurement(width: .abbreviated, usage: .road))
    }
}

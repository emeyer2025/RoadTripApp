//
//  RouteService.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/5/26.

import MapKit

enum RouteError: LocalizedError {
    case noRouteFound

    var errorDescription: String? {
        switch self {
        case .noRouteFound: return "No driving route found."
        }
    }
}

struct RouteService {
    func route(from origin: CLLocationCoordinate2D,
               to destination: CLLocationCoordinate2D,
               avoidTolls: Bool = false) async throws -> MKRoute {
        let response = try await MKDirections(request: request(from: origin, to: destination, avoidTolls: avoidTolls)).calculate()

        guard let route = response.routes.first else {
            throw RouteError.noRouteFound
        }
        return route
    }

    // Drive time only. Lighter than a full route when you don't need the path.
    func travelTime(from origin: CLLocationCoordinate2D,
                    to destination: CLLocationCoordinate2D,
                    avoidTolls: Bool = false) async throws -> TimeInterval {
        try await MKDirections(request: request(from: origin, to: destination, avoidTolls: avoidTolls))
            .calculateETA().expectedTravelTime
    }

    private func request(from origin: CLLocationCoordinate2D,
                         to destination: CLLocationCoordinate2D,
                         avoidTolls: Bool) -> MKDirections.Request {
        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: origin))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: destination))
        request.transportType = .automobile
        request.tollPreference = avoidTolls ? .avoid : .any
        return request
    }
}

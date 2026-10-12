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
               to destination: CLLocationCoordinate2D) async throws -> MKRoute {
        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: origin))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: destination))
        request.transportType = .automobile

        let response = try await MKDirections(request: request).calculate()

        guard let route = response.routes.first else {
            throw RouteError.noRouteFound
        }
        return route
    }
}

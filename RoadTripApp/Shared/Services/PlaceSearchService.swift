//
//  PlaceSearchService.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/7/26.
//

import MapKit

struct PlaceSearchService {

    func findStops(query: String,
                   categories: [MKPointOfInterestCategory]? = nil,
                   near center: CLLocationCoordinate2D,
                   radiusMeters: CLLocationDistance = 5_000) async throws -> [MKMapItem] {
        let request = Self.makeRequest(query: query, categories: categories)
        request.resultTypes = .pointOfInterest
        request.region = MKCoordinateRegion(center: center,
                                            latitudinalMeters: radiusMeters * 2,
                                            longitudinalMeters: radiusMeters * 2)
        request.regionPriority = .required
        return try await run(request)
    }

    func findDestinations(query: String,
                          categories: [MKPointOfInterestCategory]? = nil,
                          in visibleRegion: MKCoordinateRegion?) async throws -> [MKMapItem] {
        try await run(Self.destinationsRequest(query: query, categories: categories, in: visibleRegion))
    }

    // A chip means "coffee here", so MapKit must stay inside the visible map: as only a hint, it
    // returns places miles away and the camera zooms out to fit them. Typed text stays a hint,
    // so "Chick-fil-A" or an address in another town still turns up.
    static func destinationsRequest(query: String,
                                    categories: [MKPointOfInterestCategory]?,
                                    in visibleRegion: MKCoordinateRegion?) -> MKLocalSearch.Request {
        let request = makeRequest(query: query, categories: categories)
        let hasCategories = !(categories ?? []).isEmpty
        request.resultTypes = hasCategories ? .pointOfInterest : [.pointOfInterest, .address]
        if let visibleRegion {
            request.region = visibleRegion
        }
        request.regionPriority = hasCategories ? .required : .default
        return request
    }

    func search(for completion: MKLocalSearchCompletion) async throws -> [MKMapItem] {
        try await run(MKLocalSearch.Request(completion: completion))
    }

// Helpers
    
    private static func makeRequest(query: String,
                             categories: [MKPointOfInterestCategory]?) -> MKLocalSearch.Request {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        if let categories, !categories.isEmpty {
            request.pointOfInterestFilter = MKPointOfInterestFilter(including: categories)
        }
        return request
    }

    private func run(_ request: MKLocalSearch.Request) async throws -> [MKMapItem] {
        do {
            return try await MKLocalSearch(request: request).start().mapItems
        } catch let error as MKError where error.code == .placemarkNotFound {
            return []
        }
    }
}

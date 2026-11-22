//
//  PlaceSearchServiceTests.swift
//  RoadTripAppTests
//

import MapKit
import Testing
@testable import RoadTripApp

private let chapelHill = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 35.9132, longitude: -79.0558),
                                            latitudinalMeters: 3_000, longitudinalMeters: 3_000)

struct PlaceSearchServiceTests {
    // As a hint, MapKit returned cafés miles away and the camera zoomed out to fit them.
    @Test func chipSearchStaysInsideTheVisibleMap() {
        let request = PlaceSearchService.destinationsRequest(query: "coffee", categories: [.cafe], in: chapelHill)
        #expect(request.regionPriority == .required)
        #expect(request.resultTypes == .pointOfInterest)
    }

    // "Chick-fil-A" or an address in another town should still turn up.
    @Test func typedSearchCanReachPastTheMap() {
        let request = PlaceSearchService.destinationsRequest(query: "Chick-fil-A", categories: nil, in: chapelHill)
        #expect(request.regionPriority == .default)
        #expect(request.resultTypes == [.pointOfInterest, .address])
    }
}

//
//  PlaceDetailViewModel.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/12/26.
//

import Foundation
import MapKit
import Observation

@MainActor
@Observable
final class PlaceDetailViewModel {
    let recommendation: Recommendation
    var isAddedToTrip = false

    var place: Place { recommendation.place }

    init(recommendation: Recommendation) {
        self.recommendation = recommendation
    }

    func toggleAddedToTrip() {
        isAddedToTrip.toggle()
    }

    func openInMaps() {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: place.coordinate))
        item.name = place.name
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving])
    }
}

//
//  TripPlannerViewModel.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/12/26.
//

import Foundation
import MapKit
import Observation

@MainActor
@Observable
final class TripPlannerViewModel {
    var useCurrentLocation = true
    var originName = ""
    var destination: MKMapItem?

    var isShowingDestinationSearch = false
    var isShowingMap = false

    var destinationName: String {
        destination?.name ?? "Choose a destination"
    }

    var canStartTrip: Bool {
        // TODO: require a destination once DestinationSearch returns one
        true
    }

    func selectDestination(_ item: MKMapItem) {
        destination = item
        isShowingDestinationSearch = false
    }
}

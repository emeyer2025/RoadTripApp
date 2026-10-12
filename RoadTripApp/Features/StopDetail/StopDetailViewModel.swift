//
//  StopDetailViewModel.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/12/26.
//

import Foundation
import MapKit
import Observation

@MainActor
@Observable
final class StopDetailViewModel {
    let stop: Stop
    var isAddedToTrip = false

    init(stop: Stop) {
        self.stop = stop
    }

    func toggleAddedToTrip() {
        isAddedToTrip.toggle()
    }

    func openInMaps() {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: stop.coordinate))
        item.name = stop.name
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving])
    }
}

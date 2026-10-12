//
//  TripMapViewModel.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/6/26.
//

import Foundation
import Observation

@MainActor
@Observable
final class TripMapViewModel {
    var stops: [Stop] = Stop.samples
    var selectedID: Stop.ID?
    var isShowingFilters = false
    var isShowingStopDetail = false

    private let locationManager = LocationManager()

    var selectedStop: Stop? {
        stops.first { $0.id == selectedID }
    }

    func onAppear() {
        locationManager.requestPermission()
    }
}

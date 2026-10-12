//
//  SettingsViewModel.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/12/26.
//

import Foundation
import Observation

@MainActor
@Observable
final class SettingsViewModel {
    // TODO: persist with UserDefaults / @AppStorage
    var defaultMaxDetourMinutes = 10
    var showGasPrices = true
    var avoidTolls = false
}

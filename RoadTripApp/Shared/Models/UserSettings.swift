//
//  UserSettings.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/26/26.
//

import Foundation

// The Settings screen's values. One row per user in the `user_settings` table.
struct UserSettings: Codable, Equatable {
    var defaultMaxDetourMinutes = 10
    var showGasPrices = true
    var avoidTolls = false

    enum CodingKeys: String, CodingKey {
        case defaultMaxDetourMinutes = "default_max_detour_minutes"
        case showGasPrices = "show_gas_prices"
        case avoidTolls = "avoid_tolls"
    }
}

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
    var avoidTolls = false
    // Free words ("BBQ", "Chick-fil-A") that ranking matches against a place's name and categories.
    var favorites: [String] = []
    var avoid: [String] = []

    enum CodingKeys: String, CodingKey {
        case defaultMaxDetourMinutes = "default_max_detour_minutes"
        case avoidTolls = "avoid_tolls"
        case favorites
        case avoid
    }
}

extension UserSettings {
    // A copy cached on the phone before favorites and avoid existed has neither key. Without
    // this, that copy wouldn't load, and offline settings would reset to the defaults.
    // (In an extension so the memberwise init stays.)
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        defaultMaxDetourMinutes = try values.decode(Int.self, forKey: .defaultMaxDetourMinutes)
        avoidTolls = try values.decode(Bool.self, forKey: .avoidTolls)
        favorites = try values.decodeIfPresent([String].self, forKey: .favorites) ?? []
        avoid = try values.decodeIfPresent([String].self, forKey: .avoid) ?? []
    }
}

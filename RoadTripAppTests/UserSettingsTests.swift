//
//  UserSettingsTests.swift
//  RoadTripAppTests
//

import Foundation
import Testing
@testable import RoadTripApp

struct UserSettingsTests {
    private let settings = UserSettings(defaultMaxDetourMinutes: 25, avoidTolls: true,
                                        favorites: ["BBQ", "Chick-fil-A"], avoid: ["Sushi"])

    @Test func encodesWithTheDatabaseColumnNames() throws {
        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(settings)) as? [String: Any]
        #expect(Set(object?.keys.map { $0 } ?? []) == ["default_max_detour_minutes", "avoid_tolls", "favorites", "avoid"])
        #expect(object?["favorites"] as? [String] == ["BBQ", "Chick-fil-A"])
        #expect(object?["avoid"] as? [String] == ["Sushi"])
    }

    @Test func decodesARowFromTheDatabase() throws {
        let json = #"{"default_max_detour_minutes": 25, "avoid_tolls": true, "favorites": ["BBQ", "Chick-fil-A"], "avoid": ["Sushi"]}"#
        #expect(try JSONDecoder().decode(UserSettings.self, from: Data(json.utf8)) == settings)
    }

    // Settings cached on the phone before favorites and avoid existed.
    @Test func olderCopyLoadsWithEmptyLists() throws {
        let json = #"{"default_max_detour_minutes": 25, "avoid_tolls": true}"#
        let loaded = try JSONDecoder().decode(UserSettings.self, from: Data(json.utf8))
        #expect(loaded.defaultMaxDetourMinutes == 25)
        #expect(loaded.avoidTolls)
        #expect(loaded.favorites.isEmpty && loaded.avoid.isEmpty)
    }
}

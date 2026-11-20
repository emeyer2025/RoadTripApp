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

struct WordListTests {
    // The same rules as is_valid_word_list, the count limits, and word_lists_overlap.
    private func passesDatabaseChecks(_ s: UserSettings) -> Bool {
        func valid(_ list: [String]) -> Bool {
            list.count <= 20
                && list.allSatisfy { (1...50).contains($0.unicodeScalars.count) && $0 == $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                && Set(list.map { $0.lowercased() }).count == list.count
        }
        let favorites = Set(s.favorites.map { $0.lowercased() })
        return valid(s.favorites) && valid(s.avoid) && s.avoid.allSatisfy { !favorites.contains($0.lowercased()) }
    }

    @Test func trimsAndCollapsesSpaces() {
        var s = UserSettings()
        #expect(s.add("  BBQ   ribs \n", to: .favorites) == .added)
        #expect(s.favorites == ["BBQ ribs"])
    }

    @Test func repeatsMatchTheWayRankingDoes() {
        var s = UserSettings()
        for (first, again) in [("BBQ", "bbq"), ("Chick-fil-A", "chick fil a"), ("McDonald's", "McDonalds"), ("Café", "cafe")] {
            #expect(s.add(first, to: .favorites) == .added)
            #expect(s.add(again, to: .favorites) == .alreadyThere)
        }
        #expect(s.favorites == ["BBQ", "Chick-fil-A", "McDonald's", "Café"])
    }

    @Test func addingToOneListTakesItOutOfTheOther() {
        var s = UserSettings(avoid: ["Sushi", "Arby's"])
        #expect(s.add("sushi", to: .favorites) == .moved)
        #expect(s.favorites == ["sushi"])
        #expect(s.avoid == ["Arby's"])
        #expect(s.add("SUSHI", to: .avoid) == .moved)
        #expect(s.favorites.isEmpty && s.avoid == ["Arby's", "SUSHI"])
    }

    @Test func stopsAtTwentyWords() {
        var s = UserSettings(favorites: (1...20).map { "Word \($0)" }, avoid: ["Tacos"])
        #expect(s.add("Pizza", to: .favorites) == .rejected(.full))
        // A move into a full list changes neither list.
        #expect(s.add("Tacos", to: .favorites) == .rejected(.full))
        #expect(s.favorites.count == 20 && s.avoid == ["Tacos"])
        // A word already there isn't "full".
        #expect(s.add("word 3", to: .favorites) == .alreadyThere)
    }

    @Test func refusesTextWithNoLettersOrNumbers() {
        var s = UserSettings()
        for word in ["", "   ", "\n", "★★★", "🍕", "--"] {
            #expect(s.add(word, to: .avoid) == .rejected(.notAWord))
        }
        #expect(s.avoid.isEmpty)
    }

    // The database counts Unicode scalars: "👍🏽" is 1 Character but 2 scalars.
    @Test func lengthCountsLikeTheDatabase() {
        var s = UserSettings()
        #expect(s.add(String(repeating: "a", count: 50), to: .favorites) == .added)
        #expect(s.add(String(repeating: "b", count: 51), to: .favorites) == .rejected(.tooLong))
        #expect(s.add("Tacos " + String(repeating: "👍🏽", count: 22), to: .favorites) == .added)    // 50 scalars
        #expect(s.add("Pizza " + String(repeating: "👍🏽", count: 23), to: .favorites) == .rejected(.tooLong))
        // "é" typed as e + accent is stored composed, so it counts once.
        #expect(s.add(String(repeating: "e\u{301}", count: 50), to: .favorites) == .added)
    }

    @Test func removeTakesItOutOfEitherList() {
        var s = UserSettings(favorites: ["BBQ"], avoid: ["Sushi"])
        s.remove("Sushi")
        s.remove("bbq")
        #expect(s.favorites.isEmpty && s.avoid.isEmpty)
    }

    @Test func anyMixOfChangesPassesTheDatabaseChecks() {
        var s = UserSettings()
        let words = ["BBQ", " bbq ", "Café", "cafe", "Chick-fil-A", "chick fil a", "Sushi", "SUSHI",
                     String(repeating: "x", count: 60), "★"] + (1...25).map { "Spot \($0)" }
        for (i, word) in words.enumerated() {
            _ = s.add(word, to: i.isMultiple(of: 3) ? .avoid : .favorites)
            #expect(passesDatabaseChecks(s), "after adding \(word)")
        }
    }
}

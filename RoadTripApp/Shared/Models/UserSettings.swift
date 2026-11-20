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

// MARK: Favorites and Avoid

// The database refuses the whole row, detour and tolls too, if either list breaks a rule in
// 20261116000000_feedback_and_taste.sql. Change the lists only through add and remove here
// (or SettingsStore's addFavorite, addAvoid, remove), never by writing favorites or avoid.
extension UserSettings {
    enum WordList {
        case favorites, avoid

        fileprivate var keyPath: WritableKeyPath<UserSettings, [String]> {
            self == .favorites ? \.favorites : \.avoid
        }
        fileprivate var other: WordList { self == .favorites ? .avoid : .favorites }
    }

    static let maxWords = 20         // user_settings_favorites_count, user_settings_avoid_count
    static let maxWordLength = 50    // is_valid_word_list

    // Two words are the same when ranking would match them the same way ("Chick-fil-A" and
    // "chick fil a"). That's stricter than the database's lower(), so a list it accepts always saves.
    // Adding a word to one list takes it out of the other (user_settings_favorites_avoid_apart).
    mutating func add(_ word: String, to list: WordList) -> WordListResult {
        let word = Self.cleaned(word)
        let key = RankingService.words(word)
        guard !key.isEmpty else { return .rejected(.notAWord) }
        // char_length counts Unicode scalars, not Swift Characters ("👍🏽" is 2 there).
        guard word.unicodeScalars.count <= Self.maxWordLength else { return .rejected(.tooLong) }
        if self[keyPath: list.keyPath].contains(where: { RankingService.words($0) == key }) {
            return .alreadyThere
        }
        // Checked before touching the other list, so a refused move changes nothing.
        guard self[keyPath: list.keyPath].count < Self.maxWords else { return .rejected(.full) }

        let otherList = list.other.keyPath
        let wasInOther = self[keyPath: otherList].contains { RankingService.words($0) == key }
        self[keyPath: otherList].removeAll { RankingService.words($0) == key }
        self[keyPath: list.keyPath].append(word)
        return wasInOther ? .moved : .added
    }

    // Takes the word out of whichever list has it.
    mutating func remove(_ word: String) {
        let key = RankingService.words(word)
        let isMatch = { (w: String) in w == word || (!key.isEmpty && RankingService.words(w) == key) }
        favorites.removeAll(where: isMatch)
        avoid.removeAll(where: isMatch)
    }

    // Trimmed, inner spaces and line breaks made one space, and accents stored one way
    // so "é" is one scalar, the way the database counts it.
    private static func cleaned(_ word: String) -> String {
        word.precomposedStringWithCanonicalMapping
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}

// What adding a word did, for the Settings screen to show.
enum WordListResult: Equatable {
    case added
    case moved          // it was in the other list and was taken out of it
    case alreadyThere   // already in this list (ignoring case, accents, and symbols); nothing changed
    case rejected(WordListProblem)
}

enum WordListProblem: Equatable {
    case notAWord, tooLong, full, notLoaded

    var message: String {
        switch self {
        case .notAWord:  "Type a word or name, like BBQ or Chick-fil-A."
        case .tooLong:   "Keep it to \(UserSettings.maxWordLength) characters or fewer."
        case .full:      "This list holds up to \(UserSettings.maxWords) words. Remove one to add another."
        case .notLoaded: "Settings are still loading. Try again in a moment."
        }
    }
}

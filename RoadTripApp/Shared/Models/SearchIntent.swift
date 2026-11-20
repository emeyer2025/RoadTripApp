//
//  SearchIntent.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/23/26.
//

import MapKit

// What to search for and where. Built by chips, the search bar, and AI asks (AskService).
struct SearchIntent {
    let query: String
    let category: PlaceCategory?   // nil for free text like "Chick-fil-A"
    let scope: SearchScope
    let preferences: [String]      // taste words like "date night"; ranking scores them, never filters
    var mustHaves: [MustHave] = [] // hard rules; defaults to none so existing callers don't change
    var request: String? = nil     // a plain-language ask's own words, for the AI judge; nil for chips and typed text

    // What an ask was understood as, under the results title: "Restaurant · up to 10 min · date night, vibey · Drive-thru".
    var summary: String {
        var parts = [category?.displayName ?? query]
        if let category, query != category.searchQuery { parts.append(query) }   // "Restaurant · bbq"
        if case .alongRoute(let minutes, _) = scope { parts.append("up to \(minutes) min") }
        if !preferences.isEmpty { parts.append(preferences.joined(separator: ", ")) }
        let musts = MustHave.allCases.filter(mustHaves.contains).map(\.label)
        if !musts.isEmpty { parts.append(musts.joined(separator: ", ")) }
        return parts.joined(separator: " · ")
    }
}

enum SearchScope {
    case near(MKCoordinateRegion)            // usually the visible map
    case alongRoute(maxDetourMinutes: Int, avoidTolls: Bool)
}

// Things a place must have. Only what the data can check goes here;
// anything else the user asks for ("cozy") is a preference, not a rule.
enum MustHave: String, Codable, CaseIterable {
    case driveThru
    case openNow

    var label: String {
        switch self {
        case .driveThru: return "Drive-thru"
        case .openNow: return "Open now"
        }
    }
}

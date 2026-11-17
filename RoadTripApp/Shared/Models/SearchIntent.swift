//
//  SearchIntent.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/23/26.
//

import MapKit

// What to search for and where. Built by chips and the search bar now; AI search later.
struct SearchIntent {
    let query: String
    let category: PlaceCategory?   // nil for free text like "Chick-fil-A"
    let scope: SearchScope
    let preferences: [String]      // taste words like "date night"; ranking scores them, never filters
    var mustHaves: [MustHave] = [] // hard rules; defaults to none so existing callers don't change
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

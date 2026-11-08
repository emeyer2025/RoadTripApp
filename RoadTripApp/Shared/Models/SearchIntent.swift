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
    let preferences: [String]
}

enum SearchScope {
    case near(MKCoordinateRegion)            // usually the visible map
    case alongRoute(maxDetourMinutes: Int, avoidTolls: Bool)
}

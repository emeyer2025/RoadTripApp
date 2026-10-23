//
//  SearchIntent.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/23/26.
//

import CoreLocation

// What to search for and where. Built by the filter sheet now; chips and AI search later.
struct SearchIntent {
    let query: String
    let category: PlaceCategory?   // nil for free text like "Chick-fil-A"
    let scope: SearchScope
    let preferences: [String]
}

enum SearchScope {
    case near(CLLocationCoordinate2D)        // your location, an address, or the visible map
    case alongRoute(maxDetourMinutes: Int)
}

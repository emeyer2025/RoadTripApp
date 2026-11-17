//
//  PlaceCategory.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/15/26.
//

import MapKit
import SwiftUI

enum PlaceCategory: String, CaseIterable, Identifiable, Codable {
    case gas
    case coffee
    case fastFood
    case restaurant

    var id: Self { self }

    // What MapKit calls a place, as one of ours. Nil for kinds we don't have a category for.
    // Written out instead of reversing `poiCategories`, because Fast Food and Restaurant both search
    // MapKit's restaurants. A restaurant result is a Restaurant; only the Fast Food chip labels
    // places Fast Food, by passing its category to `Place(mapItem:category:)`.
    init?(poi: MKPointOfInterestCategory) {
        switch poi {
        case .gasStation: self = .gas
        case .cafe: self = .coffee
        case .restaurant: self = .restaurant
        default: return nil
        }
    }

    var displayName: String {
        switch self {
        case .gas: return "Gas"
        case .coffee: return "Coffee"
        case .fastFood: return "Fast Food"
        case .restaurant: return "Restaurant"
        }
    }

    var icon: String {
        switch self {
        case .gas: return "fuelpump.fill"
        case .coffee: return "cup.and.saucer.fill"
        case .fastFood: return "takeoutbag.and.cup.and.straw.fill"
        case .restaurant: return "fork.knife"
        }
    }

    // Not green or red: those are the Open and Closed pills, and red is also a plain address's pin.
    var color: Color {
        switch self {
        case .gas: return .blue
        case .coffee: return .brown
        case .fastFood: return .orange
        case .restaurant: return .purple
        }
    }

    var searchQuery: String {
        switch self {
        case .gas: return "gas station"
        case .coffee: return "coffee"
        case .fastFood: return "fast food"
        case .restaurant: return "restaurant"
        }
    }

    var poiCategories: [MKPointOfInterestCategory] {
        switch self {
        case .gas: return [.gasStation]
        case .coffee: return [.cafe]
        case .fastFood: return [.restaurant]
        case .restaurant: return [.restaurant]
        }
    }
}

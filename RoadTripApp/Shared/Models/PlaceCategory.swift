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

    var id: Self { self }

    var displayName: String {
        switch self {
        case .gas: return "Gas"
        case .coffee: return "Coffee"
        case .fastFood: return "Fast Food"
        }
    }

    var icon: String {
        switch self {
        case .gas: return "fuelpump.fill"
        case .coffee: return "cup.and.saucer.fill"
        case .fastFood: return "fork.knife"
        }
    }

    var color: Color {
        switch self {
        case .gas: return .blue
        case .coffee: return .brown
        case .fastFood: return .orange
        }
    }

    var searchQuery: String {
        switch self {
        case .gas: return "gas station"
        case .coffee: return "coffee"
        case .fastFood: return "fast food"
        }
    }

    var poiCategories: [MKPointOfInterestCategory] {
        switch self {
        case .gas: return [.gasStation]
        case .coffee: return [.cafe]
        case .fastFood: return [.restaurant]
        }
    }
}

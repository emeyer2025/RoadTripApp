//
//  PlaceCategoryTests.swift
//  RoadTripAppTests
//

import Foundation
import MapKit
import Testing
@testable import RoadTripApp

struct PlaceCategoryTests {
    @Test func mapKitRestaurantIsARestaurant() {
        #expect(PlaceCategory(poi: .restaurant) == .restaurant)
    }

    @Test func otherMapKitKindsKeepTheirCategory() {
        #expect(PlaceCategory(poi: .gasStation) == .gas)
        #expect(PlaceCategory(poi: .cafe) == .coffee)
        #expect(PlaceCategory(poi: .hotel) == nil)
    }

    // Only the Fast Food chip labels places Fast Food; it still searches MapKit's restaurants.
    @Test func fastFoodChipSearchesRestaurants() {
        #expect(PlaceCategory.fastFood.poiCategories == [.restaurant])
        #expect(PlaceCategory.fastFood.searchQuery == "fast food")
    }

    @Test func eachChipLooksDifferent() {
        let all = PlaceCategory.allCases
        #expect(Set(all.map(\.icon)).count == all.count)
        #expect(Set(all.map(\.color)).count == all.count)
    }

    // A newer build may add a category this one doesn't know. The place still loads, with no category.
    @Test func unknownCategoryLoadsAsNone() throws {
        let json = #"{"id": "x", "name": "Pizza Place", "category": "pizza", "latitude": 35, "longitude": -79}"#
        let place = try JSONDecoder().decode(Place.self, from: Data(json.utf8))
        #expect(place.name == "Pizza Place")
        #expect(place.category == nil)
    }
}

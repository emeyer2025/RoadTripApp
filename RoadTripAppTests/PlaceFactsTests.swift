//
//  PlaceFactsTests.swift
//  RoadTripAppTests
//

import Foundation
import Testing
@testable import RoadTripApp

struct PlaceFactsTests {
    private func decode(_ json: String) throws -> PlaceFacts {
        try JSONDecoder().decode(PlaceFacts.self, from: Data(json.utf8))
    }

    @Test func decodesTheEdgeFunctionJSON() throws {
        let facts = try decode("""
            {"foursquare_id": "4b0", "rating": 8.7, "is_open_now": true, "has_drive_thru": false,
             "categories": ["Burger Joint"], "tips": ["Great fries"]}
            """)
        #expect(facts == PlaceFacts(foursquareID: "4b0", rating: 8.7, isOpenNow: true, hasDriveThru: false,
                                    categories: ["Burger Joint"], tips: ["Great fries"]))
    }

    @Test func missingOrNullFieldsMeanNotConfirmed() throws {
        let facts = try decode(#"{"foursquare_id": "4b0", "rating": null}"#)
        #expect(facts.rating == nil)
        #expect(facts.isOpenNow == nil)
        #expect(facts.hasDriveThru == nil)
        #expect(facts.categories.isEmpty)
        #expect(facts.tips.isEmpty)
    }

    @Test(arguments: MustHave.allCases)
    func mustHaveIsYesNoOrNotConfirmed(_ mustHave: MustHave) {
        #expect(PlaceFacts(foursquareID: "a", isOpenNow: true, hasDriveThru: true).has(mustHave) == true)
        #expect(PlaceFacts(foursquareID: "b", isOpenNow: false, hasDriveThru: false).has(mustHave) == false)
        #expect(PlaceFacts(foursquareID: "c").has(mustHave) == nil)
    }

    @Test func openNowComesFromTheFacts() {
        var recommendation = Recommendation(place: Recommendation.samples[0].place)
        #expect(recommendation.isOpenNow == nil)
        recommendation.facts = PlaceFacts(foursquareID: "a", isOpenNow: false)
        #expect(recommendation.isOpenNow == false)
    }
}

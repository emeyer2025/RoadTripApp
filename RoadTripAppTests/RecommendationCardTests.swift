//
//  RecommendationCardTests.swift
//  RoadTripAppTests
//

import Foundation
import Testing
@testable import RoadTripApp

struct RecommendationCardTests {
    private func recommendation(_ facts: PlaceFacts?) -> Recommendation {
        Recommendation(place: Recommendation.samples[0].place, facts: facts)
    }

    @Test func tagsEachMustHaveOnceInOrder() {
        #expect(recommendation(nil).mustHavesToTag([.openNow, .driveThru, .openNow]) == [.driveThru, .openNow])
    }

    @Test func openNowIsLeftToTheOpenPill() {
        let known = recommendation(PlaceFacts(foursquareID: "a", isOpenNow: true))
        #expect(known.mustHavesToTag([.openNow, .driveThru]) == [.driveThru])
        let unknown = recommendation(PlaceFacts(foursquareID: "b"))
        #expect(unknown.mustHavesToTag([.openNow, .driveThru]) == [.driveThru, .openNow])
    }

    @Test func noMustHavesNoTags() {
        #expect(Recommendation.samples[3].mustHavesToTag([]).isEmpty)
    }

    @Test func ratingHasOneDecimal() {
        let english = Locale(identifier: "en_US")
        #expect(Formatters.rating(9.06, locale: english) == "9.1")
        #expect(Formatters.rating(9, locale: english) == "9.0")
        #expect(Formatters.rating(10, locale: english) == "10.0")
    }
}

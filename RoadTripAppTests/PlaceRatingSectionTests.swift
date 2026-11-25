//
//  PlaceRatingSectionTests.swift
//  RoadTripAppTests
//

import Foundation
import Testing
@testable import RoadTripApp

@MainActor
struct PlaceRatingSectionTests {
    private func visit(_ liked: Bool?, on date: Date) -> PlaceFeedback {
        PlaceFeedback(place: Recommendation.samples[0].place, liked: liked, visitedAt: date)
    }

    @Test func chosenButtonSaysSoInThePastTense() {
        #expect(PlaceRatingSection.buttonTitle(liked: true, isOn: false) == "Like")
        #expect(PlaceRatingSection.buttonTitle(liked: true, isOn: true) == "Liked")
        #expect(PlaceRatingSection.buttonTitle(liked: false, isOn: false) == "Dislike")
        #expect(PlaceRatingSection.buttonTitle(liked: false, isOn: true) == "Disliked")
    }

    @Test func statusSaysWhenAndWhatTheRatingDoes() {
        let now = Date(timeIntervalSince1970: 1_795_000_000)
        let earlier = now.addingTimeInterval(-2 * 86_400)
        // Formatted the same way so the test passes in any locale.
        let day = earlier.formatted(.dateTime.month(.abbreviated).day())
        #expect(PlaceRatingSection.status(for: visit(nil, on: earlier), now: now) == "Visited \(day)")
        #expect(PlaceRatingSection.status(for: visit(true, on: earlier), now: now)
                == "Visited \(day) · Moves up in chips and asks")
        #expect(PlaceRatingSection.status(for: visit(false, on: earlier), now: now)
                == "Visited \(day) · Moves down in chips and asks")
    }

    @Test func olderVisitShowsTheYear() {
        let now = Date(timeIntervalSince1970: 1_795_000_000)
        let lastYear = now.addingTimeInterval(-400 * 86_400)
        let day = lastYear.formatted(.dateTime.month(.abbreviated).day().year())
        #expect(PlaceRatingSection.status(for: visit(nil, on: lastYear), now: now) == "Visited \(day)")
    }
}

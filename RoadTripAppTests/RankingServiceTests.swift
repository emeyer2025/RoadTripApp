//
//  RankingServiceTests.swift
//  RoadTripAppTests
//

import Testing
@testable import RoadTripApp

struct RankingServiceTests {
    // Replaced by real scoring tests when ranking lands.
    @Test func placeholderKeepsOrderAndCount() {
        let intent = SearchIntent(query: "coffee", category: .coffee,
                                  scope: .alongRoute(maxDetourMinutes: 10, avoidTolls: false), preferences: [])
        let ranked = RankingService().rank(Recommendation.samples, intent: intent,
                                           settings: UserSettings(), feedback: PlaceFeedback.samples)
        #expect(ranked.map(\.id) == Recommendation.samples.map(\.id))
    }
}

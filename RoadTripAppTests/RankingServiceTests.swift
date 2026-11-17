//
//  RankingServiceTests.swift
//  RoadTripAppTests
//

import Testing
@testable import RoadTripApp

struct RankingServiceTests {
    // MARK: Matching

    @Test func wordsFoldCaseAccentsAndPunctuation() {
        #expect(RankingService.words("Chick-fil-A – Eastgate") == ["chick", "fil", "a", "eastgate"])
        #expect(RankingService.words("McDonald’s Café") == ["mcdonalds", "cafe"])
        #expect(RankingService.words(" – ").isEmpty)
    }

    @Test func chainNameDropsTheLocation() {
        #expect(RankingService.chainName("Chick-fil-A – Eastgate") == "chick fil a")
        #expect(RankingService.chainName("Shell - East Franklin") == "shell")
        #expect(RankingService.chainName("Chick-fil-A") == "chick fil a")
        #expect(RankingService.chainName("Time-Out") == "time out")
    }

    // Replaced by real scoring tests when ranking lands.
    @Test func placeholderKeepsOrderAndCount() {
        let intent = SearchIntent(query: "coffee", category: .coffee,
                                  scope: .alongRoute(maxDetourMinutes: 10, avoidTolls: false), preferences: [])
        let ranked = RankingService().rank(Recommendation.samples, intent: intent,
                                           settings: UserSettings(), feedback: PlaceFeedback.samples)
        #expect(ranked.map(\.id) == Recommendation.samples.map(\.id))
    }
}

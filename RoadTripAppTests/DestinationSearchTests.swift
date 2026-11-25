//
//  DestinationSearchTests.swift
//  RoadTripAppTests
//

import Testing
@testable import RoadTripApp

@MainActor
struct DestinationSearchTests {
    // Spoken words land in the search field without stray spaces.
    @Test func spokenTextBecomesTheQuery() {
        let viewModel = DestinationSearchViewModel(region: nil)
        viewModel.heard("  Austin Texas \n")
        #expect(viewModel.query == "Austin Texas")
    }

    // Each partial result replaces the last one rather than adding to it.
    @Test func laterTranscriptReplacesTheEarlierOne() {
        let viewModel = DestinationSearchViewModel(region: nil)
        viewModel.heard("Buc")
        viewModel.heard("Buc-ee's")
        #expect(viewModel.query == "Buc-ee's")
    }

    // Closing the sheet calls stop even when the mic was never used.
    @Test func stoppingWhenIdleIsHarmless() {
        let speech = SpeechRecognizer()
        speech.stop()
        #expect(!speech.isListening)
        #expect(speech.errorMessage == nil)
    }
}

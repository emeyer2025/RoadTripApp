//
//  OnboardingViewModelTests.swift
//  RoadTripAppTests
//

import CoreLocation
import Testing
@testable import RoadTripApp

@MainActor
struct OnboardingViewModelTests {
    // Nothing to ask, so Continue goes straight to the map.
    @Test(arguments: [CLAuthorizationStatus.authorizedWhenInUse, .authorizedAlways, .denied, .restricted])
    func continueFinishesRightAwayWhenThePhoneAlreadyAnswered(status: CLAuthorizationStatus) {
        let viewModel = OnboardingViewModel()
        #expect(viewModel.continueTapped(status: status))
        #expect(!viewModel.isWaitingForAnswer)
    }

    @Test func continueWaitsWhenIOSHasNotAskedYet() {
        let viewModel = OnboardingViewModel()
        #expect(!viewModel.continueTapped(status: .notDetermined))
        #expect(viewModel.isWaitingForAnswer)
    }

    // Someone could change location in the Settings app while onboarding is up; that isn't Continue.
    @Test func aStatusChangeWeDidNotAskForDoesNotFinish() {
        let viewModel = OnboardingViewModel()
        #expect(!viewModel.shouldFinish(after: .authorizedWhenInUse))
        #expect(!viewModel.shouldFinish(after: .denied))
    }

    @Test(arguments: [CLAuthorizationStatus.authorizedWhenInUse, .denied])
    func anyAnswerToOurAskFinishes(answer: CLAuthorizationStatus) {
        let viewModel = OnboardingViewModel()
        _ = viewModel.continueTapped(status: .notDetermined)
        #expect(!viewModel.shouldFinish(after: .notDetermined))   // the first status report at launch
        #expect(viewModel.shouldFinish(after: answer))
    }
}

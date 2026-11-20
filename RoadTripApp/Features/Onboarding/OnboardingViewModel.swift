//
//  OnboardingViewModel.swift
//  RoadTripApp
//

import CoreLocation
import Observation

// Continue ends onboarding, unless iOS still has to ask about location; then it waits for the answer,
// so the welcome screen stays behind the iOS prompt instead of a map with no explanation.
@MainActor
@Observable
final class OnboardingViewModel {
    private(set) var isWaitingForAnswer = false

    // True if onboarding can end now. Otherwise the view opens the iOS prompt.
    // A phone that already answered (allowed or not) has nothing to ask, so it goes straight to the map.
    func continueTapped(status: CLAuthorizationStatus) -> Bool {
        guard status == .notDetermined else { return true }
        isWaitingForAnswer = true
        return false
    }

    // Done once iOS answers the ask we made, whatever the answer.
    func shouldFinish(after status: CLAuthorizationStatus) -> Bool {
        isWaitingForAnswer && status != .notDetermined
    }
}

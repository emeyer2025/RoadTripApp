//
//  OnboardingView.swift
//  RoadTripApp
//

import SwiftUI

// Shown once, on first launch, instead of the map. One screen in the style of Apple's own welcome
// screens: what the app does, why it needs location, and a single Continue that opens the iOS prompt.
// Apple's rules for a screen before a permission prompt: one button, not "Allow", and no way around
// the prompt. The prompt's own Don't Allow is how people say no.
struct OnboardingView: View {
    @Environment(LocationManager.self) private var locationManager
    @State private var viewModel = OnboardingViewModel()
    var asksAvailable = AskService.isAvailable
    let onFinish: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                Text("Welcome to RoadTrip")
                    .font(.largeTitle.bold())
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 48)
                    .padding(.bottom, 8)

                FeatureRow(symbol: "road.lanes", color: .accentColor, title: "Stops Along Your Route",
                           text: "Find food, gas, and coffee on the road ahead, not just near you.")
                FeatureRow(symbol: "arrow.triangle.turn.up.right.diamond.fill", color: .accentColor,
                           title: "Detour Time",
                           text: "See how many minutes each stop adds to your drive.")
                // Asks are hidden everywhere without Apple Intelligence, so don't promise them here.
                if asksAvailable {
                    FeatureRow(symbol: "sparkles", color: .ai, title: "Ask in Your Own Words",
                               text: "Try “Fun dinner for a group.” Your iPhone reads it and ranks places to fit.")
                }
            }
            .padding(.horizontal, 32)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 16) {
                VStack(spacing: 6) {
                    Image(systemName: "location.fill")
                        .foregroundStyle(Color.accentColor)
                    Text("RoadTrip uses your location to search the road ahead and to start trips from where you are.")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                }
                .font(.footnote)

                Button(action: continueTapped) {
                    Text("Continue")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
            .padding(.horizontal, 32)
            .padding(.top, 12)
            .padding(.bottom, 8)
            .background(.background)
        }
        .onChange(of: locationManager.authorizationStatus) { _, status in
            if viewModel.shouldFinish(after: status) { onFinish() }
        }
    }

    private func continueTapped() {
        if viewModel.continueTapped(status: locationManager.authorizationStatus) {
            onFinish()
        } else {
            locationManager.requestPermission()
        }
    }
}

// A feature on the welcome screen: a colored symbol, a bold title, and one line about it.
private struct FeatureRow: View {
    let symbol: String
    let color: Color
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol)
                .font(.title)
                .foregroundStyle(color)
                .frame(width: 44)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                Text(text)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview("Asks available") {
    OnboardingView(asksAvailable: true) {}
        .previewEnvironment()
}

#Preview("No asks") {
    OnboardingView(asksAvailable: false) {}
        .previewEnvironment()
}

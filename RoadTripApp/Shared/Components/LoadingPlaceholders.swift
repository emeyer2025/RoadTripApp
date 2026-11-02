//
//  LoadingPlaceholders.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 11/2/26.
//

import SwiftUI

extension View {
    // Gently fades in and out so a placeholder reads as "loading". Stays still with Reduce Motion on.
    func pulsing() -> some View {
        modifier(Pulsing())
    }
}

private struct Pulsing: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isDimmed = false

    func body(content: Content) -> some View {
        content
            .opacity(isDimmed ? 0.45 : 1)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                    isDimmed = true
                }
            }
    }
}

// A gray stand-in shaped like a real result, so the layout doesn't jump when results arrive.
struct RecommendationSkeleton: View {
    var body: some View {
        RecommendationCard(recommendation: .placeholder)
            .redacted(reason: .placeholder)
            .pulsing()
            .accessibilityLabel("Loading")
    }
}

struct PlaceRowSkeleton: View {
    var body: some View {
        PlaceRow(title: "Weekend at the beach", subtitle: "Chapel Hill → Wilmington", systemImage: "bookmark.fill")
            .redacted(reason: .placeholder)
            .pulsing()
            .accessibilityLabel("Loading")
    }
}

// Says what's happening during a long load, and admits when it's slow.
struct LoadingStatusRow: View {
    let text: String
    var isSlow = false

    var body: some View {
        HStack(spacing: 10) {
            ProgressView()
            VStack(alignment: .leading, spacing: 2) {
                Text(text).font(.subheadline)
                if isSlow {
                    Text("Taking longer than usual. Your signal may be weak.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}

#Preview {
    List {
        LoadingStatusRow(text: "Checking 10 stops for detour time…", isSlow: true)
        RecommendationSkeleton()
        PlaceRowSkeleton()
    }
}

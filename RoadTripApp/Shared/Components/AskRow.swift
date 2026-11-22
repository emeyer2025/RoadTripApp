//
//  AskRow.swift
//  RoadTripApp
//

import SwiftUI

extension Color {
    // Marks AI, and only AI. Not purple: that's the Restaurant badge.
    static let ai = Color.indigo
}

// A row that runs an AI ask: a sparkle in a colored circle, then the ask and an optional subtitle.
struct AskRow: View {
    let title: String
    var subtitle: String? = nil
    // Grows with the text size so the sparkle stays inside it.
    @ScaledMetric(relativeTo: .caption) private var circle: CGFloat = 26

    var body: some View {
        Label {
            PlaceRow(title: title, subtitle: subtitle)
        } icon: {
            Image(systemName: "sparkles")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: circle, height: circle)
                .background(Color.ai, in: .circle)
        }
    }
}

#Preview {
    List {
        AskRow(title: "Food stop on the way")
        AskRow(title: "Ask “fun dinner for a group”", subtitle: "Uses your preferences")
    }
}

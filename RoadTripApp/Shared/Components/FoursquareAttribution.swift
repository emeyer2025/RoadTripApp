//
//  FoursquareAttribution.swift
//  RoadTripApp
//

import SwiftUI

// Foursquare's terms require "Powered by Foursquare" on any screen showing its data (rating, hours,
// drive-thru). Callers show it only when a place on screen has `facts`. Plain text until we have their logo.
struct FoursquareAttribution: View {
    var body: some View {
        Text("Powered by Foursquare")
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}

#Preview {
    List {
        Section {
            RecommendationCard(recommendation: Recommendation.samples[3])
        } footer: {
            FoursquareAttribution()
        }
    }
}

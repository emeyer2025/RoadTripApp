//
//  RecommendationCard.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/2/26.
//

import SwiftUI

struct RecommendationCard: View {
    let recommendation: Recommendation

    private var place: Place { recommendation.place }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(place.name, systemImage: place.icon)
                .font(.headline)
                .foregroundStyle(place.color)
            Text(recommendation.reason).font(.subheadline)
            if let fit = recommendation.routeFit {
                Text("\(fit.detourMinutes) min detour · \(fit.milesAhead, specifier: "%.1f") mi ahead")
                    .font(.caption).foregroundStyle(.secondary)
            }

            HStack {
                if let price = recommendation.gasPrice {
                    StatusPill(Formatters.gasPrice(price), color: place.color)
                }
                if let open = recommendation.isOpenNow {
                    StatusPill.openNow(open)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
    }
}

#Preview {
    RecommendationCard(recommendation: Recommendation.samples[0])
}

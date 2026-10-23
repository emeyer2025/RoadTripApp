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
            if let reason = recommendation.reason {
                Text(reason).font(.subheadline)
            } else if let address = place.address {
                Text(address).font(.subheadline).foregroundStyle(.secondary)
            }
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

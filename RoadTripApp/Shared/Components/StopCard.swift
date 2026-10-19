//
//  StopCard.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/2/26.
//

import SwiftUI

struct StopCard: View {
    let stop: Stop

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(stop.name, systemImage: stop.category.icon)
                .font(.headline)
                .foregroundStyle(stop.category.color)
            Text(stop.reason).font(.subheadline)
            Text("\(stop.detourMinutes) min detour · \(stop.milesAhead, specifier: "%.1f") mi ahead")
                .font(.caption).foregroundStyle(.secondary)

            HStack {
                if let price = stop.gasPrice {
                    StatusPill(Formatters.gasPrice(price), color: stop.category.color)
                }
                if let open = stop.isOpenNow {
                    StatusPill.openNow(open)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
    }
}

#Preview {
    StopCard(stop: Stop.samples[0])
}

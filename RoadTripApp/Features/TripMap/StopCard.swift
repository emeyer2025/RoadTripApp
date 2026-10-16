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
                    Text("$\(price, specifier: "%.2f")/gal")
                        .font(.caption.bold())
                }
                if let open = stop.isOpenNow {
                    Text(open ? "Open" : "Closed")
                        .font(.caption.bold())
                        .foregroundStyle(open ? .green : .red)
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

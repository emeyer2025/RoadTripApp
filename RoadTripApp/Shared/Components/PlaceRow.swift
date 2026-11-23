//
//  PlaceRow.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/18/26.
//

import SwiftUI

// A list row for a place: title, optional subtitle, optional leading icon.
struct PlaceRow: View {
    let title: String
    var subtitle: String? = nil
    var systemImage: String? = nil

    var body: some View {
        if let systemImage {
            Label {
                text
            } icon: {
                Image(systemName: systemImage)
            }
        } else {
            text
        }
    }

    private var text: some View {
        VStack(alignment: .leading) {
            Text(title)
            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        // Rows sit in Buttons, which center wrapped lines; a list row reads from the left.
        .multilineTextAlignment(.leading)
    }
}

#Preview {
    List {
        PlaceRow(title: "Wilmington, NC")
        PlaceRow(title: "Asheville, NC", subtitle: "Buncombe County")
        PlaceRow(title: "Chapel Hill, NC", subtitle: "Starting point", systemImage: "mappin.circle.fill")
    }
}

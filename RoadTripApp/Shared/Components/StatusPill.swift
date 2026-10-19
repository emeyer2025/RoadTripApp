//
//  StatusPill.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/18/26.
//

import SwiftUI

// A small colored tag, e.g. "Open", "Closed", or a gas price.
struct StatusPill: View {
    let text: String
    let color: Color

    init(_ text: String, color: Color = .secondary) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Text(text)
            .font(.caption.bold())
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.15), in: .capsule)
    }
}

extension StatusPill {
    static func openNow(_ isOpen: Bool) -> StatusPill {
        StatusPill(isOpen ? "Open" : "Closed", color: isOpen ? .green : .red)
    }
}

#Preview {
    HStack {
        StatusPill.openNow(true)
        StatusPill.openNow(false)
        StatusPill(Formatters.gasPrice(2.94), color: .blue)
    }
}

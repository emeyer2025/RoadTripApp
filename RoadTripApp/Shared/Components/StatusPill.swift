//
//  StatusPill.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/18/26.
//

import SwiftUI

// A small colored tag, e.g. "Open" or "Closed".
struct StatusPill: View {
    let text: String
    let color: Color
    let spokenText: String?   // what VoiceOver reads when the short text isn't clear on its own

    init(_ text: String, color: Color = .secondary, spokenText: String? = nil) {
        self.text = text
        self.color = color
        self.spokenText = spokenText
    }

    var body: some View {
        Text(text)
            .font(.caption.bold())
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.15), in: .capsule)
            .accessibilityLabel(spokenText ?? text)
    }
}

extension StatusPill {
    static func openNow(_ isOpen: Bool) -> StatusPill {
        StatusPill(isOpen ? "Open" : "Closed", color: isOpen ? .green : .red)
    }

    // A must-have the search asked for. Gray when the data can't confirm it, so it reads quieter
    // than a confirmed one. Ranking removes an explicit no, but if one gets here it says so.
    static func mustHave(_ mustHave: MustHave, has: Bool?) -> StatusPill {
        let label = mustHave.label
        switch has {
        case true?:  return StatusPill(label, color: .green, spokenText: "\(label) confirmed")
        case nil:    return StatusPill("\(label): not confirmed", spokenText: "\(label) not confirmed")
        case false?: return StatusPill("\(label): no", color: .red, spokenText: "No \(label)")
        }
    }
}

#Preview {
    VStack(alignment: .leading) {
        HStack {
            StatusPill.openNow(true)
            StatusPill.openNow(false)
        }
        StatusPill.mustHave(.driveThru, has: true)
        StatusPill.mustHave(.driveThru, has: nil)
        StatusPill.mustHave(.driveThru, has: false)
        StatusPill.mustHave(.openNow, has: nil)
    }
}

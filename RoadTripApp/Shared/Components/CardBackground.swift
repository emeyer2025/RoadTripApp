//
//  CardBackground.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/18/26.
//

import SwiftUI

extension View {
    // The frosted background used for cards and banners floating over the map.
    func cardBackground<S: Shape>(in shape: S) -> some View {
        background(.regularMaterial, in: shape)
    }

    func cardBackground() -> some View {
        cardBackground(in: .rect(cornerRadius: 16))
    }
}

#Preview {
    VStack(spacing: 20) {
        Text("Card").padding().cardBackground()
        Text("Banner").padding(8).cardBackground(in: .capsule)
    }
    .padding()
    .background(.blue.gradient)
}

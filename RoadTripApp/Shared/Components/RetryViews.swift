//
//  RetryViews.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 11/2/26.
//

import SwiftUI

// A full-screen failure with a way to try again.
struct RetryStateView: View {
    let title: String
    let message: String
    let retry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: "exclamationmark.triangle")
        } description: {
            Text(message)
        } actions: {
            Button("Try Again", action: retry)
                .buttonStyle(.borderedProminent)
        }
    }
}

// A failure inside a list, when the rest of the screen still works.
struct RetryRow: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        HStack {
            Label(message, systemImage: "exclamationmark.triangle")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Retry", action: retry)
                .buttonStyle(.borderless)
        }
    }
}

#Preview {
    VStack {
        RetryStateView(title: "Search Failed", message: "You appear to be offline.") {}
        List {
            RetryRow(message: "Couldn't load saved trips.") {}
        }
    }
}

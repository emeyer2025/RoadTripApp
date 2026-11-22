//
//  ConnectionMonitor.swift
//  RoadTripApp
//

import Foundation
import Network
import Observation

// Whether the phone has a network connection, so changes made in a dead zone can sync
// the moment signal comes back instead of at the next launch or Retry.
// "Online" means a route to the network, not that Supabase answers; a failed retry just keeps waiting.
@MainActor
@Observable
final class ConnectionMonitor {
    // Starts true so the first update at launch isn't mistaken for signal coming back.
    private(set) var isOnline = true

    @ObservationIgnored private let monitor = NWPathMonitor()

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let isOnline = path.status == .satisfied
            Task { @MainActor in self?.isOnline = isOnline }
        }
        monitor.start(queue: DispatchQueue(label: "ConnectionMonitor"))
    }

    deinit {
        monitor.cancel()
    }
}

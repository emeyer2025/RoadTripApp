//
//  PlaceDetailViewModel.swift
//  RoadTripApp
//

import CoreLocation
import Observation

// The drive time on Place Detail's Directions button, like Apple Maps' place card.
// It's extra on a button that works without it, so loading and failure both show plain "Directions":
// a spinner would look like the tap is busy, and an error about a label nobody asked for is noise.
@MainActor
@Observable
final class PlaceDetailViewModel {
    private(set) var driveTime: TimeInterval?

    @ObservationIgnored private let driveTimer: any DriveTimer

    init(driveTimer: any DriveTimer = RouteService()) {
        self.driveTimer = driveTimer
    }

    // "12 min", or nil to show plain "Directions".
    var driveTimeText: String? {
        driveTime.map(Formatters.travelTime)
    }

    // "Directions · 12 min" across the screen. Next to Add to Trip there's only room for "12 min",
    // and the button's icon still says directions. Plain "Directions" until there's a time.
    // Picked by layout, not ViewThatFits: the button lets its label measure at any width,
    // so ViewThatFits always chose the longest and the button cut it off.
    func directionsTitle(isFullWidth: Bool) -> String {
        guard let time = driveTimeText else { return "Directions" }
        return isFullWidth ? "Directions · \(time)" : time
    }

    // From your location, since Directions plans a trip from there. No location, no time.
    // Under a minute you're already there, and "0 min" would read like a mistake.
    func loadDriveTime(from origin: CLLocationCoordinate2D?, to destination: CLLocationCoordinate2D,
                       avoidTolls: Bool) async {
        driveTime = nil
        guard let origin else { return }
        let seconds = try? await driveTimer.travelTime(from: origin, to: destination, avoidTolls: avoidTolls)
        guard !Task.isCancelled, let seconds, seconds >= 60 else { return }
        driveTime = seconds
    }
}

#if DEBUG
// Stands in for MapKit so each preview shows one state of the Directions button.
struct PreviewDriveTimer: DriveTimer {
    var seconds: TimeInterval = 12 * 60
    var fails = false
    var hangs = false

    func travelTime(from origin: CLLocationCoordinate2D, to destination: CLLocationCoordinate2D,
                    avoidTolls: Bool) async throws -> TimeInterval {
        if hangs { try await Task.sleep(for: .seconds(3600)) }
        if fails { throw RouteError.noRouteFound }
        return seconds
    }
}
#endif

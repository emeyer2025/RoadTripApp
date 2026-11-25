//
//  PlaceDetailViewModelTests.swift
//  RoadTripAppTests
//

import CoreLocation
import Testing
@testable import RoadTripApp

// Answers with a set time, or fails, and remembers each ask.
private actor FakeDriveTimer: DriveTimer {
    struct Ask { let origin: CLLocationCoordinate2D; let destination: CLLocationCoordinate2D; let avoidTolls: Bool }

    private let seconds: TimeInterval?
    private(set) var asks: [Ask] = []

    init(seconds: TimeInterval?) { self.seconds = seconds }

    func travelTime(from origin: CLLocationCoordinate2D, to destination: CLLocationCoordinate2D,
                    avoidTolls: Bool) async throws -> TimeInterval {
        asks.append(Ask(origin: origin, destination: destination, avoidTolls: avoidTolls))
        guard let seconds else { throw RouteError.noRouteFound }
        return seconds
    }
}

@MainActor
struct PlaceDetailViewModelTests {
    private let here = CLLocationCoordinate2D(latitude: 35.9132, longitude: -79.0558)
    private let place = Recommendation.samples[0].place.coordinate

    @Test func showsTheDriveTimeFromYourLocation() async {
        let timer = FakeDriveTimer(seconds: 12 * 60)
        let viewModel = PlaceDetailViewModel(driveTimer: timer)
        await viewModel.loadDriveTime(from: here, to: place, avoidTolls: false)

        #expect(viewModel.driveTimeText == Formatters.travelTime(12 * 60))
        let asks = await timer.asks
        #expect(asks.count == 1)
        #expect(asks.first?.origin.latitude == here.latitude)
        #expect(asks.first?.destination.latitude == place.latitude)
    }

    // Across the screen it says both; next to Add to Trip only the time fits. Plain until there's a time.
    @Test func directionsTitleFitsTheButton() async {
        let viewModel = PlaceDetailViewModel(driveTimer: FakeDriveTimer(seconds: 12 * 60))
        #expect(viewModel.directionsTitle(isFullWidth: true) == "Directions")
        #expect(viewModel.directionsTitle(isFullWidth: false) == "Directions")

        await viewModel.loadDriveTime(from: here, to: place, avoidTolls: false)
        let time = Formatters.travelTime(12 * 60)
        #expect(viewModel.directionsTitle(isFullWidth: true) == "Directions · \(time)")
        #expect(viewModel.directionsTitle(isFullWidth: false) == time)
    }

    @Test(arguments: [false, true])
    func passesAvoidTollsThrough(avoidTolls: Bool) async {
        let timer = FakeDriveTimer(seconds: 600)
        await PlaceDetailViewModel(driveTimer: timer).loadDriveTime(from: here, to: place, avoidTolls: avoidTolls)
        #expect(await timer.asks.first?.avoidTolls == avoidTolls)
    }

    @Test func noLocationShowsPlainDirectionsWithoutAsking() async {
        let timer = FakeDriveTimer(seconds: 600)
        let viewModel = PlaceDetailViewModel(driveTimer: timer)
        await viewModel.loadDriveTime(from: nil, to: place, avoidTolls: false)

        #expect(viewModel.driveTimeText == nil)
        #expect(await timer.asks.isEmpty)
    }

    @Test func failureShowsPlainDirections() async {
        let viewModel = PlaceDetailViewModel(driveTimer: FakeDriveTimer(seconds: nil))
        await viewModel.loadDriveTime(from: here, to: place, avoidTolls: false)
        #expect(viewModel.driveTimeText == nil)
    }

    // You're already there, and "0 min" would read like a mistake.
    @Test func underAMinuteShowsPlainDirections() async {
        let viewModel = PlaceDetailViewModel(driveTimer: FakeDriveTimer(seconds: 45))
        await viewModel.loadDriveTime(from: here, to: place, avoidTolls: false)
        #expect(viewModel.driveTimeText == nil)
    }

    // A reload that comes back with no time (here, no location) mustn't leave the old one up.
    @Test func aReloadWithNoTimeClearsTheOldOne() async {
        let viewModel = PlaceDetailViewModel(driveTimer: FakeDriveTimer(seconds: 600))
        await viewModel.loadDriveTime(from: here, to: place, avoidTolls: false)
        #expect(viewModel.driveTimeText != nil)

        await viewModel.loadDriveTime(from: nil, to: place, avoidTolls: true)
        #expect(viewModel.driveTimeText == nil)
    }
}

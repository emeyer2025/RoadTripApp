import Foundation
import MapKit
import Testing
@testable import RoadTripApp

struct AppleMapsLinkTests {
    private func place(_ name: String, _ latitude: Double, _ longitude: Double) -> Place {
        Place(name: name, category: nil,
              coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude))
    }

    private func query(_ places: [Place], avoidTolls: Bool = false) throws -> [URLQueryItem] {
        let items = [TripItem(.currentLocation)] + places.map { TripItem(.place($0)) }
        let url = try #require(AppleMapsLink.directions(items: items, avoidTolls: avoidTolls))
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(components.scheme == "https")
        #expect(components.host == "maps.apple.com")
        #expect(components.path == "/directions")
        let query = try #require(components.queryItems)
        #expect(!query.contains { $0.name == "source" })
        #expect(query.filter { $0.name == "mode" }.map(\.value) == ["driving"])
        return query
    }

    @Test func emptyTripHasNoLink() {
        #expect(AppleMapsLink.directions(items: [], avoidTolls: false) == nil)
        #expect(AppleMapsLink.directions(items: [TripItem(.currentLocation)], avoidTolls: false) == nil)
    }

    @Test func destinationWithoutIntermediateStops() throws {
        let query = try query([place("Wilmington", 34.2257, -77.9447)])
        #expect(query.filter { $0.name == "destination" }.map(\.value) == ["34.2257,-77.9447"])
        #expect(!query.contains { $0.name == "waypoint" || $0.name == "avoid" })
    }

    @Test func threeStopsStayInOrderBeforeDestination() throws {
        let places = [place("Raleigh", 35.7796, -78.6382),
                      place("Fayetteville", 35.0527, -78.8784),
                      place("Coffee", 34.5, -78.0),
                      place("Wilmington", 34.2257, -77.9447)]
        let query = try query(places)
        #expect(query.filter { $0.name == "waypoint" }.map(\.value)
                == ["35.7796,-78.6382", "35.0527,-78.8784", "34.5,-78.0"])
        #expect(query.filter { $0.name == "destination" }.map(\.value) == ["34.2257,-77.9447"])
    }

    @Test func oneStopAndRepeatedPlacesArePreserved() throws {
        let home = place("Home", 35, -79)
        let query = try query([home, home])
        #expect(query.filter { $0.name == "waypoint" }.map(\.value) == ["35.0,-79.0"])
        #expect(query.filter { $0.name == "destination" }.map(\.value) == ["35.0,-79.0"])
    }

    @Test(arguments: [true, false]) func tollPreference(_ avoidTolls: Bool) throws {
        let query = try query([place("Destination", 35, -79)], avoidTolls: avoidTolls)
        #expect(query.filter { $0.name == "avoid" }.map(\.value) == (avoidTolls ? ["tolls"] : []))
    }

    @Test func namesNeverAppearInLink() throws {
        let query = try query([place("Coffee & Bagels", 35, -79), place("Food Hall & Grill", 36, -80)])
        #expect(query.filter { $0.name == "waypoint" }.map(\.value) == ["35.0,-79.0"])
        #expect(query.filter { $0.name == "destination" }.map(\.value) == ["36.0,-80.0"])
    }

    @Test func chosenStartOrUnresolvedLocationHasNoLink() {
        let destination = TripItem(.place(place("Destination", 35, -79)))
        #expect(AppleMapsLink.directions(items: [destination, destination], avoidTolls: false) == nil)
        #expect(AppleMapsLink.directions(items: [TripItem(.currentLocation), TripItem(.currentLocation), destination],
                                        avoidTolls: false) == nil)
    }
}

@MainActor
struct AppleMapsHandoffTests {
    @Test func startTripReturnsLinkAndResetsTheSheetOnlyWhenReady() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let suite = "apple-maps-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let location = LocationManager()
        location.currentLocation = CLLocationCoordinate2D(latitude: 35, longitude: -79)
        let trip = TripSession(locationManager: location, directory: directory,
                               routeDelay: .zero, routeLeg: { _, _, _ in MKRoute() })
        let model = MapHomeViewModel(tripSession: trip, locationManager: location,
                                    settings: SettingsStore(defaults: defaults),
                                    savedPlaces: SavedPlacesStore(directory: directory),
                                    feedback: FeedbackStore(directory: directory))
        model.path = [.tripPlanner]
        model.detent = .large
        #expect(model.startTrip() == nil)
        #expect(model.path == [.tripPlanner])
        #expect(model.detent == .large)

        let destination = Place(name: "Food & Coffee", category: nil,
                                coordinate: CLLocationCoordinate2D(latitude: 36, longitude: -80))
        trip.add(destination)
        trip.avoidTolls = true
        #expect(model.startTrip() == nil) // Wait for the current route, not just a destination.
        await trip.routeUpdateFinished()
        let url = try #require(model.startTrip())
        #expect(url == AppleMapsLink.directions(items: trip.items, avoidTolls: true))
        #expect(model.path.isEmpty)
        #expect(model.detent == .peek)
        #expect(trip.items.last?.place == destination)

        trip.setStart(.place(destination))
        await trip.routeUpdateFinished()
        model.path = [.tripPlanner]
        #expect(model.startTrip() == nil)
        #expect(model.path == [.tripPlanner])
    }
}

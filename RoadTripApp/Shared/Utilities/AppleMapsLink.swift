import Foundation

// Omit source so Apple Maps starts from the phone's location when it opens.
enum AppleMapsLink {
    static func directions(items: [TripItem], avoidTolls: Bool) -> URL? {
        guard items.count >= 2, items.first?.isCurrentLocation == true else { return nil }
        let places = items.dropFirst().compactMap(\.place)
        // A Current Location item in the middle can't be represented by a fixed coordinate.
        guard places.count == items.count - 1, let destination = places.last else { return nil }

        func coordinate(_ place: Place) -> String {
            "\(place.coordinate.latitude),\(place.coordinate.longitude)"
        }

        var components = URLComponents()
        components.scheme = "https"
        components.host = "maps.apple.com"
        components.path = "/directions"
        components.queryItems = [URLQueryItem(name: "destination", value: coordinate(destination))]
            + places.dropLast().map { URLQueryItem(name: "waypoint", value: coordinate($0)) }
            + [URLQueryItem(name: "mode", value: "driving")]
        if avoidTolls {
            components.queryItems?.append(URLQueryItem(name: "avoid", value: "tolls"))
        }
        return components.url
    }
}

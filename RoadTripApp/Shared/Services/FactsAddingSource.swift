//
//  FactsAddingSource.swift
//  RoadTripApp
//

import MapKit

// MapKit's places, with Foursquare's facts attached where a place matches. MapKit stays the source so
// saved places hold MapKit's data: Foursquare's terms let us store only its IDs.
// Both are searched at once, so facts add no wait unless Foursquare is slow, and then 5 seconds at most.
// If Foursquare fails or runs out of time, the MapKit places come back without facts and the search
// still works.
struct FactsAddingSource: PlaceSource {
    var base: any PlaceSource = MapKitPlaceSource()
    var facts: any PlaceFactsBackend = PlaceFactsRepository()
    var factsLimit: Duration = .seconds(5)   // both tries together; settable for tests

    func places(matching intent: SearchIntent, near center: CLLocationCoordinate2D,
                radius: CLLocationDistance) async throws -> [Recommendation] {
        async let found = base.places(matching: intent, near: center, radius: radius)
        async let foursquare = foursquarePlaces(matching: intent.query, near: center, radius: radius)
        return FactsMatcher.match(try await found, with: await foursquare)
    }

    func places(matching intent: SearchIntent, in region: MKCoordinateRegion) async throws -> [Recommendation] {
        async let found = base.places(matching: intent, in: region)
        async let foursquare = foursquarePlaces(matching: intent.query, near: region.center,
                                                radius: Self.radius(of: region))
        return FactsMatcher.match(try await found, with: await foursquare)
    }

    // One retry, inside the same time limit: a single failed call once lost a whole ask's facts.
    // Empty when both fail or time runs out.
    private func foursquarePlaces(matching query: String, near center: CLLocationCoordinate2D,
                                  radius: CLLocationDistance) async -> [FoursquarePlace] {
        let facts = facts
        // withDeadline, not withTimeout: a stalled call that ignores cancellation must not hold up MapKit's places.
        return (try? await withDeadline(factsLimit) {
            do {
                return try await facts.places(matching: query, near: center, radius: radius)
            } catch {
                try Task.checkCancellation()   // out of time: don't start a second call
                return try await facts.places(matching: query, near: center, radius: radius)
            }
        }) ?? []
    }

    // From the middle of the region to a corner, so the whole visible map is covered.
    static func radius(of region: MKCoordinateRegion) -> CLLocationDistance {
        let north = region.span.latitudeDelta / 2 * 111_000
        let east = region.span.longitudeDelta / 2 * 111_000 * cos(region.center.latitude * .pi / 180)
        return min(max((north * north + east * east).squareRoot(), 1), PlaceFactsRepository.maxRadius)
    }
}

// Which Foursquare place, if any, is the same business as a MapKit place.
enum FactsMatcher {
    // Two listings of one business can sit on different spots of the same lot.
    static let maxDistance: CLLocationDistance = 150

    // A MapKit place gets facts only from the one Foursquare place within 150 m whose name matches.
    // None, or two that could be it, means no facts: a wrong rating is worse than none.
    // Each Foursquare place is used at most once.
    static func match(_ places: [Recommendation], with foursquare: [FoursquarePlace]) -> [Recommendation] {
        var used = Set<String>()
        return places.map { recommendation in
            guard recommendation.facts == nil else { return recommendation }
            let place = CLLocation(latitude: recommendation.place.coordinate.latitude,
                                   longitude: recommendation.place.coordinate.longitude)
            let candidates = foursquare.filter { candidate in
                !used.contains(candidate.facts.foursquareID)
                    && sameName(recommendation.place.name, candidate.name)
                    && place.distance(from: CLLocation(latitude: candidate.latitude, longitude: candidate.longitude))
                        <= maxDistance
            }
            guard candidates.count == 1, let match = candidates.first else { return recommendation }
            used.insert(match.facts.foursquareID)
            var matched = recommendation
            matched.facts = match.facts
            return matched
        }
    }

    // Same words ("McDonald's" and "McDonalds"), the same chain ("Starbucks – Franklin St" and
    // "Starbucks"), or one name starting with the other ("Chick-fil-A" and "Chick-fil-A Eastgate").
    // The shorter name needs 4 letters or more, so "Ab" doesn't match every "Ab…" nearby.
    static func sameName(_ a: String, _ b: String) -> Bool {
        let aWords = chainWords(a), bWords = chainWords(b)
        let (shorter, longer) = aWords.count <= bWords.count ? (aWords, bWords) : (bWords, aWords)
        guard shorter.joined().count >= 4 else { return aWords == bWords && !aWords.isEmpty }
        return Array(longer.prefix(shorter.count)) == shorter
    }

    // The name before " – " as plain words: "Starbucks – Franklin St" → ["starbucks"].
    private static func chainWords(_ name: String) -> [String] {
        RankingService.words(RankingService.chainName(name))
    }
}

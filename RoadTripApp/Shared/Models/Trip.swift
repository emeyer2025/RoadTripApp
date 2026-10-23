//
//  Trip.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/12/26.
//

import Foundation

// A planned or saved road trip.
struct Trip: Identifiable {
    let id = UUID()

    var name: String
    var originName: String
    var destinationName: String
    var stops: [Place]
    var createdAt: Date = .now
}

// Hard coded trips
extension Trip {
    static let samples: [Trip] = [
        Trip(name: "Weekend at the beach",
             originName: "Chapel Hill, NC",
             destinationName: "Wilmington, NC",
             stops: Recommendation.samples.prefix(2).map(\.place)),

        Trip(name: "Mountains",
             originName: "Chapel Hill, NC",
             destinationName: "Asheville, NC",
             stops: [])
    ]
}

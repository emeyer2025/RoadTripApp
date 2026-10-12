//
//  SavedTripsViewModel.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/12/26.
//

import Foundation
import Observation

@MainActor
@Observable
final class SavedTripsViewModel {
    // TODO: load from SwiftData instead of samples
    var trips: [Trip] = Trip.samples

    func delete(at offsets: IndexSet) {
        trips.remove(atOffsets: offsets)
    }
}

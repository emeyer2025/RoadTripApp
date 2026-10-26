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
    var trips: [Trip] = []
    private(set) var isLoading = false
    var errorMessage: String?

    private let repository = TripRepository()

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            trips = try await repository.fetchTrips()
            errorMessage = nil
        } catch {
            errorMessage = "Couldn't load saved trips."
        }
    }

    func delete(at offsets: IndexSet) {
        let removed = offsets.map { trips[$0] }
        trips.remove(atOffsets: offsets)
        Task {
            do {
                for trip in removed {
                    try await repository.deleteTrip(id: trip.id)
                }
            } catch {
                await load()   // puts back anything that wasn't deleted
                errorMessage = "Couldn't delete the trip."
            }
        }
    }
}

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
    private(set) var isShowingOfflineCopy = false
    private(set) var errorMessage: String?

    private let repository = TripRepository()

    // Shows the copy on this phone right away, then swaps in fresh data if it can get it.
    func load() async {
        guard !isLoading else { return }
        if trips.isEmpty {
            trips = repository.cachedTrips()
        }
        isLoading = true
        defer { isLoading = false }
        do {
            trips = try await repository.fetchTrips()
            isShowingOfflineCopy = false
            errorMessage = nil
        } catch {
            guard !Task.isCancelled else { return }
            isShowingOfflineCopy = !trips.isEmpty
            errorMessage = trips.isEmpty ? error.userMessage : nil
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
                errorMessage = "Couldn't delete the trip. \(error.userMessage)"
            }
        }
    }
}

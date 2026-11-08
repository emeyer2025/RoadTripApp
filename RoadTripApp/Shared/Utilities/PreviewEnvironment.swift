//
//  PreviewEnvironment.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/23/26.
//

#if DEBUG
import SwiftUI

extension View {
    // The app's shared state, set up the same way RoadTripAppApp does it. For #Preview only.
    func previewEnvironment(_ configure: (MapHomeViewModel) -> Void = { _ in }) -> some View {
        let locationManager = LocationManager()
        let tripSession = TripSession(locationManager: locationManager)
        let savedPlaces = SavedPlacesStore()
        let mapHome = MapHomeViewModel(tripSession: tripSession, locationManager: locationManager,
                                       savedPlaces: savedPlaces)
        configure(mapHome)
        return environment(locationManager)
            .environment(tripSession)
            .environment(savedPlaces)
            .environment(mapHome)
    }
}
#endif

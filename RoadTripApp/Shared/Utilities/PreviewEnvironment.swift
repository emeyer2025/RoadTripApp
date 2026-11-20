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
        let settings = SettingsStore()
        let savedPlaces = SavedPlacesStore()
        let feedback = FeedbackStore()
        let mapHome = MapHomeViewModel(tripSession: tripSession, locationManager: locationManager,
                                       settings: settings, savedPlaces: savedPlaces, feedback: feedback)
        configure(mapHome)
        return environment(locationManager)
            .environment(tripSession)
            .environment(settings)
            .environment(savedPlaces)
            .environment(feedback)
            .environment(mapHome)
    }
}
#endif

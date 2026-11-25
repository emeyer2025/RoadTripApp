//
//  PlaceDetailView.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/12/26.
//

import MapKit
import SwiftUI

// Full info for one place, with actions to get directions, add it to the trip, save it, or like or dislike it.
struct PlaceDetailView: View {
    let recommendation: Recommendation
    var mustHaves: [MustHave] = []   // what the search asked for, when this place came from one

    @Environment(MapHomeViewModel.self) private var mapHome
    @Environment(TripSession.self) private var tripSession
    @Environment(SavedPlacesStore.self) private var savedPlaces
    @Environment(LocationManager.self) private var locationManager
    @Environment(SettingsStore.self) private var settings
    @State private var isConfirmingNewTrip = false
    @State private var viewModel: PlaceDetailViewModel

    init(recommendation: Recommendation, mustHaves: [MustHave] = [],
         driveTimer: any DriveTimer = RouteService()) {
        self.recommendation = recommendation
        self.mustHaves = mustHaves
        _viewModel = State(initialValue: PlaceDetailViewModel(driveTimer: driveTimer))
    }

    private var place: Place { recommendation.place }

    var body: some View {
        List {
            RecommendationCard(recommendation: recommendation, mustHaves: mustHaves)

            tripButtons

            PlaceRatingSection(place: place)

            if place.phoneNumber != nil || place.website != nil {
                Section {
                    if let phone = place.phoneNumber, let url = phoneURL(phone) {
                        Link(destination: url) {
                            Label(phone, systemImage: "phone")
                        }
                    }
                    if let website = place.website {
                        Link(destination: website) {
                            Label(website.host() ?? "Website", systemImage: "safari")
                        }
                    }
                }
            }

            Section {
                let isSaved = savedPlaces.contains(place.id)
                Button(isSaved ? "Remove from Saved" : "Save",
                       systemImage: isSaved ? "bookmark.fill" : "bookmark") {
                    savedPlaces.toggle(place)
                }

                Button("Directions in Apple Maps") {
                    place.mapItem.openInMaps(launchOptions: [
                        MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving
                    ])
                }
            } footer: {
                if recommendation.facts != nil {
                    FoursquareAttribution()
                }
            }
        }
        .navigationTitle(place.name)
        .confirmationDialog("Replace your current trip?", isPresented: $isConfirmingNewTrip,
                            titleVisibility: .visible) {
            Button("New Trip to \(place.name)", role: .destructive) {
                mapHome.planTrip(to: place)
            }
        } message: {
            Text("Your stops will be removed. To keep them, use Add to Trip instead.")
        }
    }

    // Like Apple Maps' place card: Directions is the big button, unless there's already a trip,
    // and then adding to it is the likelier choice. A place already in the trip says so;
    // tapping it still opens the planner (addToTrip skips the duplicate).
    private var tripButtons: some View {
        Section {
            HStack {
                if tripSession.hasTrip {
                    let isInTrip = tripSession.contains(place.id)
                    Button {
                        mapHome.addToTrip(recommendation)
                    } label: {
                        Label(isInTrip ? "In Your Trip" : "Add to Trip",
                              systemImage: isInTrip ? "checkmark.circle.fill" : "plus.circle.fill")
                            .frame(maxWidth: .infinity)
                            .foregroundStyle(.white)   // a list tints icons blue, which vanishes on the blue button
                    }
                    .buttonStyle(.borderedProminent)

                    directionsButton(isProminent: false)
                } else {
                    directionsButton(isProminent: true)
                }
            }
            .controlSize(.large)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            // Again when your location first shows up or Avoid Tolls changes, not on every GPS fix.
            .task(id: DriveTimeKey(placeID: place.id, hasLocation: locationManager.currentLocation != nil,
                                   avoidTolls: settings.settings.avoidTolls)) {
                await viewModel.loadDriveTime(from: locationManager.currentLocation, to: place.coordinate,
                                              avoidTolls: settings.settings.avoidTolls)
            }
        }
    }

    private struct DriveTimeKey: Equatable {
        let placeID: Place.ID
        let hasLocation: Bool
        let avoidTolls: Bool
    }

    // The text shrinks a little rather than cut off: next to Add to Trip on the small screen,
    // even "Directions" runs a few points over.
    @ViewBuilder
    private func directionsButton(isProminent: Bool) -> some View {
        let button = Button {
            directions()
        } label: {
            Label(viewModel.directionsTitle(isFullWidth: isProminent),
                  systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity)
                .foregroundStyle(isProminent ? Color.white : Color.accentColor)
                .animation(.default, value: viewModel.driveTimeText)
        }
        .accessibilityLabel("Directions")
        .accessibilityValue(viewModel.driveTimeText.map { "\($0) drive" } ?? "")
        if isProminent {
            button.buttonStyle(.borderedProminent)
        } else {
            button.buttonStyle(.bordered)
        }
    }

    // Replacing a plain A-to-B trip loses nothing, so only a trip with stops asks first.
    private func directions() {
        if tripSession.items.count > 2 {
            isConfirmingNewTrip = true
        } else {
            mapHome.planTrip(to: place)
        }
    }

    private func phoneURL(_ phone: String) -> URL? {
        URL(string: "tel:" + phone.filter { $0.isNumber || $0 == "+" })
    }
}

#Preview {
    NavigationStack {
        PlaceDetailView(recommendation: Recommendation.samples[0])
    }
    .previewEnvironment()
}

#Preview("In Your Trip") {
    NavigationStack {
        PlaceDetailView(recommendation: Recommendation.samples[0])
    }
    .previewEnvironment { model in
        model.planTrip(to: Recommendation.samples[0].place)
        model.path = []
    }
}

#Preview("No reviews data") {
    NavigationStack {
        PlaceDetailView(recommendation: Recommendation(place: Recommendation.samples[0].place))
    }
    .previewEnvironment()
}

#if DEBUG
// Downtown Chapel Hill, so the drive-time previews have somewhere to start from.
@MainActor private func previewLocation() -> LocationManager {
    let manager = LocationManager()
    manager.currentLocation = CLLocationCoordinate2D(latitude: 35.9132, longitude: -79.0558)
    return manager
}

#Preview("Drive time") {
    NavigationStack {
        PlaceDetailView(recommendation: Recommendation.samples[0], driveTimer: PreviewDriveTimer())
            .environment(previewLocation())
    }
    .previewEnvironment()
}

#Preview("Drive time, in a trip") {
    NavigationStack {
        PlaceDetailView(recommendation: Recommendation.samples[0],
                        driveTimer: PreviewDriveTimer(seconds: 95 * 60))
            .environment(previewLocation())
    }
    .previewEnvironment { model in
        model.planTrip(to: Recommendation.samples[1].place)
        model.path = []
    }
}

#Preview("Drive time loading") {
    NavigationStack {
        PlaceDetailView(recommendation: Recommendation.samples[0], driveTimer: PreviewDriveTimer(hangs: true))
            .environment(previewLocation())
    }
    .previewEnvironment()
}

#Preview("Drive time failed") {
    NavigationStack {
        PlaceDetailView(recommendation: Recommendation.samples[0], driveTimer: PreviewDriveTimer(fails: true))
            .environment(previewLocation())
    }
    .previewEnvironment()
}
#endif

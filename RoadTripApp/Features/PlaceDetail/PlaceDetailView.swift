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
    @State private var isConfirmingNewTrip = false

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
        }
    }

    @ViewBuilder
    private func directionsButton(isProminent: Bool) -> some View {
        let button = Button {
            directions()
        } label: {
            Label("Directions", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                .frame(maxWidth: .infinity)
                .foregroundStyle(isProminent ? Color.white : Color.accentColor)
        }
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

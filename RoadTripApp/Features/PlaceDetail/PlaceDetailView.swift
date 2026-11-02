//
//  PlaceDetailView.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/12/26.
//

import MapKit
import SwiftUI

// Full info for one stop, with actions to add it or get directions.
struct PlaceDetailView: View {
    let recommendation: Recommendation

    @Environment(TripSession.self) private var tripSession
    @Environment(SettingsStore.self) private var settings

    private var place: Place { recommendation.place }

    var body: some View {
        List {
            RecommendationCard(recommendation: recommendation,
                               showsGasPrice: settings.settings.showGasPrices)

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
                Button(tripSession.hasStop(place) ? "Remove from Trip" : "Add to Trip") {
                    tripSession.toggleStop(place)
                }
                .disabled(!tripSession.canStartTrip)

                Button("Directions in Apple Maps") {
                    place.mapItem.openInMaps(launchOptions: [
                        MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving
                    ])
                }
            } footer: {
                if !tripSession.canStartTrip {
                    Text("Plan a trip to add stops to it.")
                }
            }
        }
        .navigationTitle(place.name)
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

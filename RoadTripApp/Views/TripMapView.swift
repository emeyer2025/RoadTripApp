//
//  TripMapView.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/2/26.
//

import SwiftUI
import MapKit

struct TripMapView: View {
    @StateObject private var locationManager = LocationManager()
    @State private var stops = Stop.samples
    @State private var selectedID: Stop.ID?

    var body: some View {
        Map(selection: $selectedID) {
            UserAnnotation()

            ForEach(stops) { stop in
                Marker(stop.name, systemImage: stop.icon, coordinate: stop.coordinate)
                    .tint(stop.color)
                    .tag(stop.id)
            }
        }
        .onAppear {
            locationManager.requestPermission()
        }
        .safeAreaInset(edge: .bottom) {
            if let stop = stops.first(where: { $0.id == selectedID }) {
                StopCard(stop: stop)
                    .background(.regularMaterial, in: .rect(cornerRadius: 16))
                    .padding()
            }
        }
    }
}

#Preview {
    TripMapView()
}

//
//  TripMapView.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/2/26.
//

import SwiftUI
import MapKit

struct TripMapView: View {
    @State private var viewModel = TripMapViewModel()

    var body: some View {
        Map(selection: $viewModel.selectedID) {
            UserAnnotation()

            ForEach(viewModel.stops) { stop in
                Marker(stop.name, systemImage: stop.category.icon, coordinate: stop.coordinate)
                    .tint(stop.category.color)
                    .tag(stop.id)
            }
        }
        .onAppear {
            viewModel.onAppear()
        }
        .safeAreaInset(edge: .bottom) {
            if let stop = viewModel.selectedStop {
                Button {
                    viewModel.isShowingStopDetail = true
                } label: {
                    StopCard(stop: stop)
                }
                .buttonStyle(.plain)
                .background(.regularMaterial, in: .rect(cornerRadius: 16))
                .padding()
            }
        }
        .toolbar {
            Button("Filters", systemImage: "line.3.horizontal.decrease.circle") {
                viewModel.isShowingFilters = true
            }
        }
        .navigationDestination(isPresented: $viewModel.isShowingStopDetail) {
            if let stop = viewModel.selectedStop {
                StopDetailView(stop: stop)
            }
        }
        .sheet(isPresented: $viewModel.isShowingFilters) {
            NavigationStack {
                StopFiltersView()
            }
        }
    }
}

#Preview {
    NavigationStack {
        TripMapView()
    }
}

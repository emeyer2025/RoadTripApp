//
//  CategoryBadge.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 10/18/26.
//

import SwiftUI

// A stop category's icon and name, tinted with its color.
struct CategoryBadge: View {
    let category: PlaceCategory

    var body: some View {
        Label(category.displayName, systemImage: category.icon)
            .foregroundStyle(category.color)
    }
}

#Preview {
    VStack(alignment: .leading, spacing: 12) {
        ForEach(PlaceCategory.allCases) { category in
            CategoryBadge(category: category)
        }
    }
}

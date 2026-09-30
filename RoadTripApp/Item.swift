//
//  Item.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 9/30/26.
//

import Foundation
import SwiftData

@Model
final class Item {
    var timestamp: Date
    
    init(timestamp: Date) {
        self.timestamp = timestamp
    }
}

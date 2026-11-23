//
//  PlaceFacts.swift
//  RoadTripApp
//

import Foundation

// What the reviews service knows about a place. Any field can be missing:
// nil means "not confirmed", never "no".
struct PlaceFacts: Equatable, Sendable {
    let foursquareID: String
    var rating: Double? = nil      // 0–10
    var isOpenNow: Bool? = nil
    var hasDriveThru: Bool? = nil
    var categories: [String] = []  // Foursquare's own, like "Thai Restaurant"; used to match favorites
    var tips: [String] = []        // up to 3 short ones

    // true or false when the data says so, nil when it can't confirm it.
    func has(_ mustHave: MustHave) -> Bool? {
        switch mustHave {
        case .driveThru: return hasDriveThru
        case .openNow: return isOpenNow
        }
    }
}

// Decodable only: Foursquare's terms say we can't store its data, so nothing should be able to save it.
// A missing list decodes as empty, so one sparse place can't fail the whole response.
extension PlaceFacts: Decodable {
    private enum CodingKeys: String, CodingKey {
        case foursquareID = "foursquare_id"
        case rating
        case isOpenNow = "is_open_now"
        case hasDriveThru = "has_drive_thru"
        case categories
        case tips
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        foursquareID = try values.decode(String.self, forKey: .foursquareID)
        rating = try values.decodeIfPresent(Double.self, forKey: .rating)
        isOpenNow = try values.decodeIfPresent(Bool.self, forKey: .isOpenNow)
        hasDriveThru = try values.decodeIfPresent(Bool.self, forKey: .hasDriveThru)
        categories = try values.decodeIfPresent([String].self, forKey: .categories) ?? []
        tips = try values.decodeIfPresent([String].self, forKey: .tips) ?? []
    }
}

extension PlaceFacts {
    // Made-up facts for previews and tests, in the same order as Recommendation.samples.
    static let samples: [PlaceFacts] = [
        PlaceFacts(foursquareID: "sample-shell", isOpenNow: true,              // no rating: ranks as neutral
                   categories: ["Gas Station"]),
        PlaceFacts(foursquareID: "sample-time-out", rating: 8.6, isOpenNow: true, hasDriveThru: false,
                   categories: ["Southern Food Restaurant"], tips: ["Biscuits are the move"]),
        PlaceFacts(foursquareID: "sample-starbucks", rating: 7.4, isOpenNow: false, // drive-thru not confirmed
                   categories: ["Coffee Shop"]),
        PlaceFacts(foursquareID: "sample-chick-fil-a", rating: 9.1, isOpenNow: true, hasDriveThru: true,
                   categories: ["Fast Food Restaurant"], tips: ["Drive-thru line moves fast"])
    ]
}

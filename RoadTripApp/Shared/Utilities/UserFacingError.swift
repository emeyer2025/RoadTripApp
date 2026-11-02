//
//  UserFacingError.swift
//  RoadTripApp
//
//  Created by Nikhil Budamagunta on 11/2/26.
//

import Foundation
import MapKit

extension Error {
    // Plain words for the screen instead of "The operation couldn't be completed".
    var userMessage: String {
        let error = self as NSError
        if error.domain == NSURLErrorDomain {
            switch error.code {
            case NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost, NSURLErrorDataNotAllowed:
                return "You appear to be offline. Check your connection and try again."
            case NSURLErrorTimedOut, NSURLErrorCannotConnectToHost, NSURLErrorCannotFindHost:
                return "Couldn't reach the server. Check your connection and try again."
            default:
                break
            }
        }
        if error.domain == MKErrorDomain {
            switch MKError.Code(rawValue: UInt(error.code)) {
            case .loadingThrottled:
                return "Too many searches at once. Wait a moment and try again."
            case .serverFailure, .unknown:
                return "Apple Maps isn't responding. Check your connection and try again."
            default:
                break
            }
        }
        return localizedDescription
    }
}

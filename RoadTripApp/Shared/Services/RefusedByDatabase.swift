//
//  RefusedByDatabase.swift
//  RoadTripApp
//

import Foundation

// The database turned a change down because it broke one of the schema's rules.
// Unlike a lost connection, sending it again would fail the same way.
// Repositories throw it; SyncedList drops a change that gets it instead of retrying.
struct RefusedByDatabase: Error {}

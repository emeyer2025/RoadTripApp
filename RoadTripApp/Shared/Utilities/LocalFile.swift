//
//  LocalFile.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 11/8/26.
//

import Foundation

// One value kept on the phone as a JSON file, so it survives the app closing.
// Stored in Application Support: hidden from the user, backed up, and never cleared by iOS the way Caches can be.
struct LocalFile<Value: Codable> {
    let url: URL

    init(name: String, directory: URL) {
        url = directory.appending(path: "\(name).json")
    }

    // Nil the first time, or if the file can't be read.
    func read() -> Value? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Value.self, from: data)
    }

    // `.atomic` writes a temporary file and swaps it in, so closing the app mid-write can't leave half a file.
    // If writing fails the app keeps working from memory; only the copy for next launch is missing.
    func write(_ value: Value) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(value).write(to: url, options: .atomic)
    }
}

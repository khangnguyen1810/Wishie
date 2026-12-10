//
//  WidgetSnapshotReader.swift
//  Wishie
//

import Foundation

/// Location of the snapshot files inside the App Group container. Foundation-only: shared with the widget extension.
enum WidgetStorage {
    static let appGroupId = "group.com.khangnguyen.Wishie"

    /// `<container>/widget`, or `nil` when the App Group isn't available (entitlement missing or misconfigured).
    static func rootDirectory() -> URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroupId)?
            .appendingPathComponent("widget", isDirectory: true)
    }

    static let snapshotFileName = "snapshot.json"
    static let accountFileName = "account.json"
    static let imagesDirectoryName = "images"

    static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

/// On-disk marker of the account whose session is active; the widget only shows a snapshot that matches it.
struct WidgetAccountMarker: Codable, Sendable, Equatable {
    let userId: String
}

/// Read-only access to what the app wrote. Never throws: any problem reads as "nothing to show".
struct WidgetSnapshotReader: Sendable {
    private let root: URL

    init(root: URL) {
        self.root = root
    }

    func snapshot() -> WidgetSnapshot? {
        guard let data = try? Data(contentsOf: root.appendingPathComponent(WidgetStorage.snapshotFileName)),
              let snapshot = try? WidgetStorage.makeDecoder().decode(WidgetSnapshot.self, from: data),
              snapshot.version == WidgetSnapshot.currentVersion
        else { return nil }
        return snapshot
    }

    func accountUserId() -> String? {
        guard let data = try? Data(contentsOf: root.appendingPathComponent(WidgetStorage.accountFileName)),
              let marker = try? WidgetStorage.makeDecoder().decode(WidgetAccountMarker.self, from: data)
        else { return nil }
        return marker.userId
    }

    func imageURL(for fileName: String) -> URL? {
        let url = root
            .appendingPathComponent(WidgetStorage.imagesDirectoryName, isDirectory: true)
            .appendingPathComponent(fileName)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
}

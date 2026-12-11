//
//  ShareInbox.swift
//  Wishie
//

import Foundation
import OSLog

/// One product shared from the share extension, waiting for the app to upload it. Foundation-only: shared with the extension.
struct PendingShareItem: Codable, Sendable, Equatable, Identifiable {
    static let currentVersion = 1

    let version: Int
    let id: String
    let userId: String
    let wishlistId: String
    let wishlistName: String
    let url: String
    let name: String
    let imageFile: String?
    let createdAt: Date
    var attemptCount: Int
}

enum ShareInboxError: Error, Equatable {
    case full
    case unavailable
    case writeFailed
}

protocol ShareInboxStoring: Sendable {
    func pendingItems() async -> [PendingShareItem]
    func add(_ item: PendingShareItem, imageJPEG: Data?) async throws(ShareInboxError)
    func update(_ item: PendingShareItem) async
    func remove(id: String) async
    func imageData(for item: PendingShareItem) async -> Data?
    func removeAll() async
}

/// Folder-backed inbox: one `<id>.json` per item plus an optional `<id>.jpg`.
/// Readers never throw: unreadable or newer-version files read as "nothing there" and are left on disk.
actor ShareInboxStore: ShareInboxStoring {
    static let maxItems = 20

    private static let logger = Logger(subsystem: "com.khangnguyen.Wishie", category: "ShareInboxStore")

    private static let jsonExtension = "json"

    private let root: URL

    init(root: URL) {
        self.root = root
    }

    /// `<container>/share/inbox`, or `nil` when the App Group isn't available.
    static func appGroupRoot() -> URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: WidgetStorage.appGroupId)?
            .appendingPathComponent("share", isDirectory: true)
            .appendingPathComponent("inbox", isDirectory: true)
    }

    func pendingItems() -> [PendingShareItem] {
        let decoder = WidgetStorage.makeDecoder()
        return jsonFiles()
            .compactMap { try? decoder.decode(PendingShareItem.self, from: Data(contentsOf: $0)) }
            .filter { item in
                // A newer extension wrote it; a later app update will read it.
                guard item.version <= PendingShareItem.currentVersion else {
                    Self.logger.notice("Skipping shared item \(item.id, privacy: .public) with newer version \(item.version, privacy: .public)")
                    return false
                }
                return true
            }
            .sorted { $0.createdAt < $1.createdAt }
    }

    func add(_ item: PendingShareItem, imageJPEG: Data?) throws(ShareInboxError) {
        guard jsonFiles().count < Self.maxItems else { throw .full }
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        } catch {
            throw .unavailable
        }

        let imageFile = imageJPEG == nil ? nil : "\(item.id).jpg"
        // Image first: a JSON file never points at an image that isn't on disk yet.
        if let imageJPEG, let imageFile {
            do {
                try imageJPEG.write(to: root.appendingPathComponent(imageFile), options: .atomic)
            } catch {
                throw .writeFailed
            }
        }

        let stored = PendingShareItem(
            version: item.version,
            id: item.id,
            userId: item.userId,
            wishlistId: item.wishlistId,
            wishlistName: item.wishlistName,
            url: item.url,
            name: item.name,
            imageFile: imageFile,
            createdAt: item.createdAt,
            attemptCount: item.attemptCount
        )
        do {
            let data = try WidgetStorage.makeEncoder().encode(stored)
            try data.write(to: jsonURL(for: item.id), options: .atomic)
        } catch {
            removeFile(named: imageFile)
            throw .writeFailed
        }
    }

    /// Does nothing for an item that is gone: a sign-out may have wiped the inbox while a drain was settling it.
    func update(_ item: PendingShareItem) {
        let url = jsonURL(for: item.id)
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        guard let data = try? WidgetStorage.makeEncoder().encode(item) else { return }
        try? data.write(to: url, options: .atomic)
    }

    func remove(id: String) {
        removeFile(named: "\(id).\(Self.jsonExtension)")
        removeFile(named: "\(id).jpg")
    }

    func imageData(for item: PendingShareItem) -> Data? {
        guard let imageFile = item.imageFile else { return nil }
        return try? Data(contentsOf: root.appendingPathComponent(imageFile))
    }

    func removeAll() {
        let urls = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        urls.forEach { try? FileManager.default.removeItem(at: $0) }
    }

    private func jsonURL(for id: String) -> URL {
        root.appendingPathComponent("\(id).\(Self.jsonExtension)")
    }

    private func jsonFiles() -> [URL] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        return urls.filter { $0.pathExtension == Self.jsonExtension }
    }

    private func removeFile(named name: String?) {
        guard let name else { return }
        try? FileManager.default.removeItem(at: root.appendingPathComponent(name))
    }
}

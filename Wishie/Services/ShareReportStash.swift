//
//  ShareReportStash.swift
//  Wishie
//

import Foundation
import OSLog
import os

/// Keeps what a background drain did until the app is next in the foreground and can tell the user.
protocol ShareReportStashing: Sendable {
    /// Appends `report` to what is stored for `userId`; a stash left by another user is replaced.
    func merge(_ report: ShareDrainReport, userId: String)
    /// Returns and clears the stash. A stash that belongs to another user is cleared and not returned.
    func take(userId: String) -> ShareDrainReport?
}

final class FileShareReportStash: ShareReportStashing {
    static let shared = FileShareReportStash(
        url: URL.applicationSupportDirectory.appending(path: "share-drain-report.json")
    )

    private struct Stored: Codable {
        let userId: String
        var report: ShareDrainReport
    }

    private static let logger = Logger(subsystem: "com.khangnguyen.Wishie", category: "ShareReportStash")

    private let url: URL
    private let lock = OSAllocatedUnfairLock()

    init(url: URL) {
        self.url = url
    }

    func merge(_ report: ShareDrainReport, userId: String) {
        lock.withLock {
            var stored = read()
            if let current = stored, current.userId == userId {
                stored = Stored(userId: userId, report: current.report.merged(with: report))
            } else {
                stored = Stored(userId: userId, report: report)
            }
            write(stored)
        }
    }

    func take(userId: String) -> ShareDrainReport? {
        lock.withLock {
            guard let stored = read() else { return nil }
            try? FileManager.default.removeItem(at: url)
            return stored.userId == userId ? stored.report : nil
        }
    }

    private func read() -> Stored? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Stored.self, from: data)
    }

    private func write(_ stored: Stored?) {
        guard let stored else { return }
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try JSONEncoder().encode(stored).write(to: url, options: .atomic)
        } catch {
            Self.logger.error("Cannot stash share report: \(error.localizedDescription, privacy: .public)")
        }
    }
}

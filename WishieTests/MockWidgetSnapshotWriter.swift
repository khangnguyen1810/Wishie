import Foundation
@testable import Wishie

actor MockWidgetSnapshotWriter: WidgetSnapshotWriting {
    private(set) var snapshots: [WidgetSnapshot] = []
    private(set) var accountUserIds: [String] = []
    private(set) var clearAllCount = 0

    func write(_ snapshot: WidgetSnapshot) async { snapshots.append(snapshot) }
    func setAccount(userId: String) async { accountUserIds.append(userId) }
    func clearAll() async { clearAllCount += 1 }

    /// Writers are fired from detached tasks; poll briefly instead of sleeping a fixed time.
    func waitUntil(timeout: Duration = .seconds(2), _ condition: @Sendable (isolated MockWidgetSnapshotWriter) -> Bool) async {
        let deadline = ContinuousClock.now + timeout
        while !condition(self) && ContinuousClock.now < deadline {
            await Task.yield()
        }
    }
}

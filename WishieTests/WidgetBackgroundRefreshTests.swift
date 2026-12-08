import BackgroundTasks
import Foundation
import Testing
@testable import Wishie

@Suite struct WidgetBackgroundRefreshTests {
    @Test func makeRequest_usesTaskIdAndFourHourDelay() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let request = WidgetBackgroundRefresh.makeRequest(now: now)
        #expect(request.identifier == WidgetBackgroundRefresh.taskId)
        #expect(request.earliestBeginDate == now.addingTimeInterval(4 * 3600))
    }

    @Test func schedule_submitsOneRequest() {
        var submitted: [BGAppRefreshTaskRequest] = []
        WidgetBackgroundRefresh.schedule(hasSession: true, submit: { submitted.append($0) })
        #expect(submitted.count == 1)
        #expect(submitted.first?.identifier == WidgetBackgroundRefresh.taskId)
    }

    @Test func schedule_whenSignedOut_submitsNothing() {
        var submitted: [BGAppRefreshTaskRequest] = []
        WidgetBackgroundRefresh.schedule(hasSession: false, submit: { submitted.append($0) })
        #expect(submitted.isEmpty)
    }

    @Test func schedule_whenSubmitThrows_doesNotCrash() {
        WidgetBackgroundRefresh.schedule(hasSession: true, submit: { _ in throw URLError(.unknown) })
    }

    @Test func syncAccountMarker_withSession_setsAccount() async {
        let writer = MockWidgetSnapshotWriter()
        let session = AuthSession(accessToken: "a", refreshToken: "r", userId: "u1", email: "e@x.com")
        await WidgetBackgroundRefresh.syncAccountMarker(session: session, writer: writer)
        #expect(await writer.accountUserIds == ["u1"])
    }

    @Test func syncAccountMarker_withoutSession_doesNothing() async {
        let writer = MockWidgetSnapshotWriter()
        await WidgetBackgroundRefresh.syncAccountMarker(session: nil, writer: writer)
        #expect(await writer.accountUserIds.isEmpty)
    }
}

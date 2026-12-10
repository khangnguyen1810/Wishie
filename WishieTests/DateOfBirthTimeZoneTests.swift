import Testing
import Foundation
@testable import Wishie

/// A date of birth is a calendar day: what the user picks must go out as that day and come back
/// as that day, both east (UTC+7) and west (UTC-8) of UTC. Each test binds the zone with
/// `WishieDateFormatting.$calendar`, the same seam production reads by default.
struct DateOfBirthTimeZoneTests {
    private static func calendar(_ identifier: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: identifier)!
        return calendar
    }

    static let zones = [calendar("Asia/Ho_Chi_Minh"), calendar("America/Los_Angeles")]

    /// 15 Mar 1995 at local midnight, which is a different UTC day in UTC+7.
    private static func birthday(in calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: 1995, month: 3, day: 15))!
    }

    private static func sentDateOfBirth(_ endpoint: Endpoint?) throws -> String? {
        guard case .json(let data) = try #require(endpoint?.body) else { return nil }
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        return json?["dateOfBirth"] as? String
    }

    @Test(arguments: zones)
    func signUpSendsThePickedDay(_ calendar: Calendar) async throws {
        try await WishieDateFormatting.$calendar.withValue(calendar) {
            let stubClient = StubAPIClient()
            stubClient.sendResults = [AuthSession(accessToken: "a", refreshToken: "r", userId: "u1", email: "a@b.com")]
            let service = AuthenticateService(apiClient: stubClient, sessionStore: SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil), userDocumentBridge: NoOpAuthUserDocumentBridge())
            let request = SignUpRequest(firstName: "A", lastName: "B", email: "a@b.com", phone: "1", password: "password1", dateOfBirth: Self.birthday(in: calendar))

            _ = try await service.signUp(request)

            #expect(try Self.sentDateOfBirth(stubClient.sentEndpoints.first) == "1995-03-15")
        }
    }

    @Test(arguments: zones)
    func profileEditSendsThePickedDay(_ calendar: Calendar) async throws {
        try await WishieDateFormatting.$calendar.withValue(calendar) {
            let stubClient = StubAPIClient()
            stubClient.sendResults = [ProfileResponse(id: "u1", firstName: "A", lastName: "B", email: "a@b.com", phone: "1", dateOfBirth: "1995-03-15T00:00:00.000Z", avatarUrl: nil, interests: [], hasCompletedInterestsSetup: true, createdAt: "2026-01-01T00:00:00.000Z")]
            let service = AuthenticateService(apiClient: stubClient, sessionStore: SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil))
            // The picker can hand back any time on the day, not just midnight.
            let lateEvening = calendar.date(byAdding: .minute, value: 23 * 60 + 59, to: Self.birthday(in: calendar))!

            try await service.updateUserInfo(userId: "u1", firstName: "A", lastName: "B", phone: "1", dateOfBirth: lateEvening)

            #expect(try Self.sentDateOfBirth(stubClient.sentEndpoints.first) == "1995-03-15")
        }
    }

    @Test(arguments: zones)
    func signUpRouteSendsThePickedDay(_ calendar: Calendar) throws {
        try WishieDateFormatting.$calendar.withValue(calendar) {
            var signUp = SignUpRequest()
            signUp.dateOfBirth = Self.birthday(in: calendar)

            let request = try APIRoute.signup(signUp).asURLRequest()

            let body = try #require(request.httpBody)
            let json = try JSONSerialization.jsonObject(with: body) as? [String: String]
            #expect(json?["dateOfBirth"] == "1995-03-15")
        }
    }

    // The server echoes "1995-03-15" back as that day at UTC midnight.
    @Test(arguments: zones, ["1995-03-15", "1995-03-15T00:00:00.000Z"])
    func profileReadsTheDateOfBirthAsTheSameLocalDay(_ calendar: Calendar, _ echoed: String) {
        WishieDateFormatting.$calendar.withValue(calendar) {
            let profile = ProfileResponse(id: "u1", firstName: "A", lastName: "B", email: "a@b.com", phone: "1", dateOfBirth: echoed, avatarUrl: nil, interests: [], hasCompletedInterestsSetup: true, createdAt: "2026-01-01T00:00:00.000Z")

            let user = UserModel(profile: profile)

            #expect(user.dateOfBirth == Self.birthday(in: calendar))
        }
    }

    @Test(arguments: zones)
    func joinPreviewReadsTheDueDateAsTheSameLocalDay(_ calendar: Calendar) {
        WishieDateFormatting.$calendar.withValue(calendar) {
            let response = WishlistInfoResponse(id: "w1", name: "Birthday", description: "", dueDate: "2027-01-07T00:00:00.000Z", colorTheme: "coral", itemCount: 3, ownerName: nil)

            let preview = WishlistJoinPreview(code: "ABC123", response: response)

            #expect(preview.dueDate == calendar.date(from: DateComponents(year: 2027, month: 1, day: 7)))
        }
    }
}

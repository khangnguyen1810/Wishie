import Testing
import Foundation
@testable import Wishie

struct WishieDateFormattingTests {
    private static func calendar(_ identifier: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: identifier)!
        return calendar
    }

    private static func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0, in calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private static let saigon = calendar("Asia/Ho_Chi_Minh")
    private static let losAngeles = calendar("America/Los_Angeles")

    @Test func dayStringFormatsAsYYYYMMDD() {
        let utc = Self.calendar("UTC")
        #expect(WishieDateFormatting.dayString(from: Self.date(2000, 1, 1, in: utc), calendar: utc) == "2000-01-01")
    }

    // The owner picked Thu 7 Jan in UTC+7; local midnight is 6 Jan 17:00 UTC, which used to go out as "2027-01-06".
    @Test func dayStringKeepsTheLocalDayEastOfUTC() {
        let midnight = Self.date(2027, 1, 7, in: Self.saigon)
        let lateEvening = Self.date(2027, 1, 7, 23, 59, in: Self.saigon)

        #expect(WishieDateFormatting.dayString(from: midnight, calendar: Self.saigon) == "2027-01-07")
        #expect(WishieDateFormatting.dayString(from: lateEvening, calendar: Self.saigon) == "2027-01-07")
    }

    @Test func dayStringKeepsTheLocalDayWestOfUTC() {
        let lateEvening = Self.date(2027, 1, 7, 23, 30, in: Self.losAngeles)
        #expect(WishieDateFormatting.dayString(from: lateEvening, calendar: Self.losAngeles) == "2027-01-07")
    }

    // The server stores "2027-01-07" as 2027-01-07T00:00:00.000Z: that is a calendar day, not an instant.
    @Test(arguments: ["2027-01-07", "2027-01-07T00:00:00.000Z", "2027-01-07T00:00:00Z"])
    func parseServerDateReadsADayAsThatLocalDay(_ string: String) throws {
        for calendar in [Self.saigon, Self.losAngeles] {
            let parsed = try #require(WishieDateFormatting.parseServerDate(string, calendar: calendar))
            #expect(parsed == Self.date(2027, 1, 7, in: calendar))
        }
    }

    @Test func dueDateRoundTripsThroughTheServerFormatInUTCPlus7() throws {
        let picked = Self.date(2027, 1, 7, in: Self.saigon)
        let sent = WishieDateFormatting.dayString(from: picked, calendar: Self.saigon)
        // What the server echoes back after `new Date("2027-01-07")`.
        let echoed = "\(sent)T00:00:00.000Z"

        let read = try #require(WishieDateFormatting.parseServerDate(echoed, calendar: Self.saigon))
        #expect(Self.saigon.isDate(read, inSameDayAs: picked))
    }

    // Older rows hold a real instant (local midnight in UTC), so keep those as instants.
    @Test func parseServerDateKeepsATimestampWithATimeAsAnInstant() throws {
        let parsed = try #require(WishieDateFormatting.parseServerDate("2026-08-07T10:00:00.000Z", calendar: Self.saigon))
        #expect(parsed == Date(timeIntervalSince1970: 1_786_096_800))
    }

    @Test func parseServerDateReturnsNilForGarbage() {
        #expect(WishieDateFormatting.parseServerDate("not-a-date") == nil)
    }
}

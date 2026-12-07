import Foundation
import Synchronization

/// Due dates and birthdays are calendar days, not instants. The server takes them as
/// "yyyy-MM-dd" and echoes them back as that day at UTC midnight ("2027-01-07T00:00:00.000Z"),
/// so both directions work on the day in the user's own time zone. Going through UTC instead
/// shifted every day by one in zones east of UTC (local midnight in UTC+7 is the previous day).
///
/// The wire format is always the Gregorian calendar, whatever calendar the device uses (a Thai
/// Buddhist calendar would otherwise send the year as 2570). Only the time zone comes from the user.
enum WishieDateFormatting {
    /// The calendar whose time zone decides which day a date falls on. The device's calendar by
    /// default; tests bind it per task (`$calendar.withValue`) to run in a fixed zone without
    /// touching the process-wide `NSTimeZone.default`, which parallel tests would race on.
    @TaskLocal static var calendar: Calendar = .autoupdatingCurrent

    /// The day `date` falls on in `calendar`'s time zone, as "yyyy-MM-dd".
    static func dayString(from date: Date, calendar: Calendar = WishieDateFormatting.calendar) -> String {
        formatters.withLock { $0.dayFormatter(for: calendar.timeZone).string(from: date) }
    }

    /// The start of the "yyyy-MM-dd" day `string` names, in `calendar`'s time zone, or nil when
    /// it isn't exactly that format or isn't a real day ("2027-02-30").
    static func day(from string: String, calendar: Calendar = WishieDateFormatting.calendar) -> Date? {
        // Parsed in UTC, where every day has a midnight, then rebuilt locally: a strict formatter
        // in a zone whose DST starts at midnight (America/Santiago) can't parse that day at all.
        guard let utcDay = formatters.withLock({ $0.dayFormatter(for: .gmt).date(from: string) }) else { return nil }
        let parts = gregorian(in: .gmt).dateComponents([.year, .month, .day], from: utcDay)
        return startOfDay(year: parts.year, month: parts.month, day: parts.day, in: calendar.timeZone)
    }

    /// Reads a **date-only** server field (`dueDate`, `dateOfBirth`), never a real timestamp such
    /// as `createdAt`. A "yyyy-MM-dd" string, or a timestamp at exactly 00:00:00 UTC, is taken to
    /// be that calendar day and returned as its start in `calendar`'s time zone; that is how the
    /// server echoes a day back, but it would also move a genuine event that happened at UTC
    /// midnight. Any other timestamp is kept as the instant it is (older rows stored local
    /// midnight as UTC). Returns nil when the string is neither.
    static func parseServerDate(_ string: String, calendar: Calendar = WishieDateFormatting.calendar) -> Date? {
        if let day = day(from: string, calendar: calendar) {
            return day
        }
        // ISO8601DateFormatter rolls "2027-02-30T..." over to 2 March, so check the day part first.
        guard day(from: String(string.prefix(10)), calendar: gregorian(in: .gmt)) != nil,
              let instant = formatters.withLock({ $0.timestamp(from: string) }) else { return nil }
        let parts = gregorian(in: .gmt).dateComponents([.year, .month, .day, .hour, .minute, .second, .nanosecond], from: instant)
        guard parts.hour == 0, parts.minute == 0, parts.second == 0, (parts.nanosecond ?? 0) < 1_000_000 else {
            return instant
        }
        return startOfDay(year: parts.year, month: parts.month, day: parts.day, in: calendar.timeZone) ?? instant
    }

    /// In a zone whose DST starts at midnight that day has no 00:00, so its start is 01:00.
    private static func startOfDay(year: Int?, month: Int?, day: Int?, in timeZone: TimeZone) -> Date? {
        let local = gregorian(in: timeZone)
        return local.date(from: DateComponents(year: year, month: month, day: day)).map { local.startOfDay(for: $0) }
    }

    private static func gregorian(in timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    /// Building a `DateFormatter` is expensive and these run for every wishlist and profile we
    /// decode, so formatters are built once per time zone. `Mutex` owns them and every format and
    /// parse runs inside the lock, so no formatter (which isn't `Sendable`) ever leaves it.
    private static let formatters = Mutex(Formatters())

    private struct Formatters {
        private var dayFormatters: [String: DateFormatter] = [:]
        private let fractionalTimestamp: ISO8601DateFormatter = {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            return formatter
        }()
        private let plainTimestamp = ISO8601DateFormatter()

        mutating func dayFormatter(for timeZone: TimeZone) -> DateFormatter {
            if let cached = dayFormatters[timeZone.identifier] {
                return cached
            }
            let formatter = DateFormatter()
            formatter.calendar = WishieDateFormatting.gregorian(in: timeZone)
            formatter.timeZone = timeZone
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyy-MM-dd"
            formatter.isLenient = false
            dayFormatters[timeZone.identifier] = formatter
            return formatter
        }

        func timestamp(from string: String) -> Date? {
            fractionalTimestamp.date(from: string) ?? plainTimestamp.date(from: string)
        }
    }
}

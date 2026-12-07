import Foundation

/// Due dates and birthdays are calendar days, not instants. The server takes them as
/// "yyyy-MM-dd" and echoes them back as that day at UTC midnight ("2027-01-07T00:00:00.000Z"),
/// so both directions work on the day in the user's own calendar. Going through UTC instead
/// shifted every day by one in zones east of UTC (local midnight in UTC+7 is the previous day).
enum WishieDateFormatting {
    /// "yyyy-MM-dd" in the device's current calendar and time zone.
    static var dateOnly: DateFormatter { dayFormatter(calendar: .current) }

    /// The day `date` falls on in `calendar`, as "yyyy-MM-dd".
    static func dayString(from date: Date, calendar: Calendar = .current) -> String {
        dayFormatter(calendar: calendar).string(from: date)
    }

    /// A "yyyy-MM-dd" string, or a timestamp at exactly UTC midnight, is read as that calendar day
    /// and returned as its start in `calendar`. Any other timestamp is a real instant (older rows
    /// stored local midnight as UTC) and is returned as is.
    static func parseServerDate(_ string: String, calendar: Calendar = .current) -> Date? {
        if let day = dayFormatter(calendar: calendar).date(from: string) {
            return calendar.startOfDay(for: day)
        }
        guard let instant = parseTimestamp(string) else { return nil }
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        let parts = utc.dateComponents([.year, .month, .day, .hour, .minute, .second, .nanosecond], from: instant)
        guard parts.hour == 0, parts.minute == 0, parts.second == 0, (parts.nanosecond ?? 0) < 1_000_000 else {
            return instant
        }
        return calendar.date(from: DateComponents(year: parts.year, month: parts.month, day: parts.day)) ?? instant
    }

    private static func parseTimestamp(_ string: String) -> Date? {
        let fractionalFormatter = ISO8601DateFormatter()
        fractionalFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractionalFormatter.date(from: string) ?? ISO8601DateFormatter().date(from: string)
    }

    private static func dayFormatter(calendar: Calendar) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.isLenient = false
        return formatter
    }
}

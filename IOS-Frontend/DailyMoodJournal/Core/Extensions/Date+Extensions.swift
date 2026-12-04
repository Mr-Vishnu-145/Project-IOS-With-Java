import Foundation

extension Date {

    /// Returns a friendly time-of-day greeting appropriate for the current hour.
    func timeOfDayGreeting(calendar: Calendar = .current) -> String {
        let hour = calendar.component(.hour, from: self)
        switch hour {
        case 5..<12:
            return "Good morning"
        case 12..<17:
            return "Good afternoon"
        case 17..<22:
            return "Good evening"
        default:
            return "Good night"
        }
    }

    /// Returns the start of the day (00:00:00) for this date.
    func startOfDay(calendar: Calendar = .current) -> Date {
        calendar.startOfDay(for: self)
    }

    /// Returns the end of the day (23:59:59) for this date.
    func endOfDay(calendar: Calendar = .current) -> Date {
        let start = calendar.startOfDay(for: self)
        return calendar.date(byAdding: DateComponents(day: 1, second: -1), to: start) ?? self
    }

    /// Returns the inclusive start of the current week based on the user's locale calendar.
    func startOfWeek(calendar: Calendar = .current) -> Date {
        let components = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: self)
        return calendar.date(from: components) ?? startOfDay(calendar: calendar)
    }

    /// Returns `true` if this date falls within the same calendar week as `referenceDate`.
    func isInSameWeek(as referenceDate: Date, calendar: Calendar = .current) -> Bool {
        calendar.isDate(self, equalTo: referenceDate, toGranularity: .weekOfYear)
    }

    /// Human-readable full date string (e.g., "Tuesday, Nov 25, 2026").
    var formattedFullDate: String {
        formatted(.dateTime.weekday(.wide).month(.abbreviated).day().year())
    }

    /// Compact date string for list rows (e.g., "Nov 25, 2026").
    var formattedMediumDate: String {
        formatted(date: .abbreviated, time: .omitted)
    }

    /// Full date and time string for detail metadata.
    var formattedDateTime: String {
        formatted(date: .abbreviated, time: .shortened)
    }
}

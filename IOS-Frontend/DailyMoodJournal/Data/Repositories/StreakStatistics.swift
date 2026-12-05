import Foundation

struct StreakStatistics: Codable, Equatable, Sendable {
    let currentStreak: Int
    let longestStreak: Int
    let weeklyGoal: Int
    let entriesThisWeek: Int
    let todayLogged: Bool
    let activeDatesThisWeek: [Date]
    let activeDatesInMonth: [Date]
    let totalActiveDays: Int

    static let empty = StreakStatistics(
        currentStreak: 0,
        longestStreak: 0,
        weeklyGoal: AppConfiguration.defaultWeeklyGoal,
        entriesThisWeek: 0,
        todayLogged: false,
        activeDatesThisWeek: [],
        activeDatesInMonth: [],
        totalActiveDays: 0
    )
}

/// Deterministic local-calendar streak calculator used for unit tests and offline consistency.
enum StreakCalculator {
    static func calculate(
        from entries: [JournalEntry],
        referenceDate: Date = Date(),
        weeklyGoal: Int = AppConfiguration.defaultWeeklyGoal,
        calendar: Calendar = .current
    ) -> StreakStatistics {
        let clampedGoal = max(1, min(7, weeklyGoal))
        let refDay = calendar.startOfDay(for: referenceDate)

        let uniqueDays = Set(entries.map { calendar.startOfDay(for: $0.journalDate) })
        let sortedDays = uniqueDays.sorted()

        let todayLogged = uniqueDays.contains(refDay)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: refDay)

        var currentStreak = 0
        var cursor: Date? = todayLogged ? refDay : (yesterday.flatMap { uniqueDays.contains($0) ? $0 : nil })
        while let day = cursor, uniqueDays.contains(day) {
            currentStreak += 1
            cursor = calendar.date(byAdding: .day, value: -1, to: day)
        }

        var longestStreak = 0
        var run = 0
        var previous: Date?
        for day in sortedDays {
            if let prev = previous,
               let nextExpected = calendar.date(byAdding: .day, value: 1, to: prev),
               calendar.isDate(nextExpected, inSameDayAs: day) {
                run += 1
            } else {
                run = 1
            }
            longestStreak = max(longestStreak, run)
            previous = day
        }

        let activeThisWeek = sortedDays.filter { calendar.isDate($0, equalTo: refDay, toGranularity: .weekOfYear) }
        let activeInMonth = sortedDays.filter { calendar.isDate($0, equalTo: refDay, toGranularity: .month) }

        return StreakStatistics(
            currentStreak: currentStreak,
            longestStreak: longestStreak,
            weeklyGoal: clampedGoal,
            entriesThisWeek: activeThisWeek.count,
            todayLogged: todayLogged,
            activeDatesThisWeek: activeThisWeek,
            activeDatesInMonth: activeInMonth,
            totalActiveDays: uniqueDays.count
        )
    }
}

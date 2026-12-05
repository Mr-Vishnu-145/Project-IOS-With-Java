import Foundation

struct MemoriesCollection: Codable, Equatable, Sendable {
    let onThisDay: [JournalEntry]
    let previousMonths: [JournalEntry]
    let favorites: [JournalEntry]
    let timeline: [JournalEntry]

    static let empty = MemoriesCollection(
        onThisDay: [],
        previousMonths: [],
        favorites: [],
        timeline: []
    )
}

/// Local memory filtering helper matching backend leap-year and calendar-boundary rules.
enum MemoryFilterHelper {
    static func buildCollection(
        from entries: [JournalEntry],
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> MemoriesCollection {
        let sorted = entries.sorted {
            if $0.journalDate != $1.journalDate {
                return $0.journalDate > $1.journalDate
            }
            return $0.createdAt > $1.createdAt
        }

        let refComponents = calendar.dateComponents([.year, .month, .day], from: referenceDate)
        let refYear = refComponents.year ?? 0
        let refMonth = refComponents.month ?? 1
        let refDay = refComponents.day ?? 1
        let isLeapRefYear = (refYear % 4 == 0 && refYear % 100 != 0) || (refYear % 400 == 0)
        let isNonLeapFeb28 = !isLeapRefYear && refMonth == 2 && refDay == 28

        let monthStart = calendar.date(from: DateComponents(year: refYear, month: refMonth, day: 1)) ?? referenceDate.startOfDay(calendar: calendar)
        let thirtyDaysAgo = calendar.date(byAdding: .day, value: -30, to: referenceDate.startOfDay(calendar: calendar)) ?? monthStart

        let onThisDay = sorted.filter { entry in
            let comps = calendar.dateComponents([.year, .month, .day], from: entry.journalDate)
            guard let y = comps.year, y < refYear else { return false }
            let exact = comps.month == refMonth && comps.day == refDay
            let leapFallback = isNonLeapFeb28 && comps.month == 2 && comps.day == 29
            return exact || leapFallback
        }

        let previousMonths = sorted.filter { $0.journalDate < monthStart }
        let favorites = sorted.filter { $0.isFavorite }
        let timeline = sorted.filter { $0.journalDate < thirtyDaysAgo }

        return MemoriesCollection(
            onThisDay: onThisDay,
            previousMonths: previousMonths,
            favorites: favorites,
            timeline: timeline
        )
    }
}

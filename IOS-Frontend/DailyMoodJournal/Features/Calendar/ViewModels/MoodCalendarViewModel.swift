import Foundation
import Observation

@MainActor
@Observable
final class MoodCalendarViewModel {

    var displayedMonth: Date
    var selectedDate: Date
    var highlightedMood: Mood? = nil

    private(set) var entriesByDay: [Date: [JournalEntry]] = [:]
    private(set) var isLoading: Bool = false
    private(set) var errorMessage: String?

    private let repository: any JournalRepository
    private let calendar: Calendar
    private var changeToken: NotificationToken?

    init(
        repository: any JournalRepository,
        calendar: Calendar = .current,
        notificationCenter: NotificationCenter = .default
    ) {
        self.repository = repository
        self.calendar = calendar
        let today = calendar.startOfDay(for: Date())
        self.displayedMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: today)) ?? today
        self.selectedDate = today

        self.changeToken = NotificationToken(
            notificationCenter: notificationCenter,
            name: AppConfiguration.journalDataDidChangeNotification
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.loadEntries()
            }
        }
    }

    var monthTitle: String {
        displayedMonth.formatted(.dateTime.month(.wide).year())
    }

    var weekdaySymbols: [String] {
        calendar.shortWeekdaySymbols
    }

    /// Leading empty cells + all dates of `displayedMonth` aligned with `calendar.firstWeekday`.
    var monthGridDays: [Date?] {
        guard let range = calendar.range(of: .day, in: .month, for: displayedMonth),
              let firstOfMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: displayedMonth)) else {
            return []
        }

        let firstWeekdayOfMonth = calendar.component(.weekday, from: firstOfMonth)
        let leadingEmptyCount = (firstWeekdayOfMonth - calendar.firstWeekday + 7) % 7
        var cells: [Date?] = Array(repeating: nil, count: leadingEmptyCount)

        for day in range {
            if let date = calendar.date(byAdding: .day, value: day - 1, to: firstOfMonth) {
                cells.append(calendar.startOfDay(for: date))
            }
        }
        return cells
    }

    var selectedDayEntries: [JournalEntry] {
        entriesByDay[calendar.startOfDay(for: selectedDate)] ?? []
    }

    var selectedDayMoodSummary: [(mood: Mood, count: Int)] {
        var counts: [Mood: Int] = [:]
        for entry in selectedDayEntries {
            counts[entry.mood, default: 0] += 1
        }
        return counts.map { ($0.key, $0.value) }.sorted { $0.count > $1.count }
    }

    func entries(on date: Date) -> [JournalEntry] {
        entriesByDay[calendar.startOfDay(for: date)] ?? []
    }

    func primaryMood(on date: Date) -> Mood? {
        entries(on: date).first?.mood
    }

    func previousMonth() {
        if let prev = calendar.date(byAdding: .month, value: -1, to: displayedMonth) {
            displayedMonth = prev
        }
    }

    func nextMonth() {
        if let next = calendar.date(byAdding: .month, value: 1, to: displayedMonth) {
            displayedMonth = next
        }
    }

    func jumpToToday() {
        let today = calendar.startOfDay(for: Date())
        displayedMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: today)) ?? today
        selectedDate = today
    }

    func selectDate(_ date: Date) {
        selectedDate = calendar.startOfDay(for: date)
    }

    func toggleMoodHighlight(_ mood: Mood) {
        highlightedMood = highlightedMood == mood ? nil : mood
    }

    func loadEntries() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let allEntries = try await repository.fetchEntries(filter: JournalFilter(), sortBy: .newestFirst)
            var grouped: [Date: [JournalEntry]] = [:]
            for entry in allEntries {
                let dayKey = calendar.startOfDay(for: entry.journalDate)
                grouped[dayKey, default: []].append(entry)
            }
            entriesByDay = grouped
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

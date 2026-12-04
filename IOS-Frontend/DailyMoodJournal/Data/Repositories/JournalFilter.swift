import Foundation

/// Supported sort orders for journal queries.
enum JournalSortOption: String, CaseIterable, Identifiable, Sendable {
    case newestFirst = "newestFirst"
    case oldestFirst = "oldestFirst"
    case createdNewestFirst = "createdNewestFirst"
    case createdOldestFirst = "createdOldestFirst"
    case recentlyUpdated = "recentlyUpdated"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .newestFirst: return "Journal Date (Newest)"
        case .oldestFirst: return "Journal Date (Oldest)"
        case .createdNewestFirst: return "Created Date (Newest)"
        case .createdOldestFirst: return "Created Date (Oldest)"
        case .recentlyUpdated: return "Recently Updated"
        }
    }

    /// Sort options highlighted in the Search & Filter screen.
    static var searchSortOptions: [JournalSortOption] {
        [.newestFirst, .oldestFirst, .recentlyUpdated]
    }

    /// Sort options highlighted in the main Journal List screen.
    static var listSortOptions: [JournalSortOption] {
        [.newestFirst, .oldestFirst, .createdNewestFirst, .createdOldestFirst]
    }
}

/// Encapsulates all search text and facet filters that can be combined together.
struct JournalFilter: Equatable, Sendable {
    var searchText: String = ""
    var mood: Mood?
    var category: JournalCategory?
    var status: EntryStatus?
    var pinnedOnly: Bool = false
    var useDateRange: Bool = false
    var startDate: Date?
    var endDate: Date?

    var trimmedSearchText: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Indicates whether any search query or facet filter is currently active.
    var hasActiveFilters: Bool {
        !trimmedSearchText.isEmpty ||
        mood != nil ||
        category != nil ||
        status != nil ||
        pinnedOnly ||
        (useDateRange && (startDate != nil || endDate != nil))
    }

    /// Count of active filter facets (excluding the live search text) for badge display.
    var activeFacetCount: Int {
        var count = 0
        if mood != nil { count += 1 }
        if category != nil { count += 1 }
        if status != nil { count += 1 }
        if pinnedOnly { count += 1 }
        if useDateRange && (startDate != nil || endDate != nil) { count += 1 }
        return count
    }

    /// Evaluates whether a given `JournalEntry` satisfies all active filter criteria.
    func matches(_ entry: JournalEntry, calendar: Calendar = .current) -> Bool {
        if !trimmedSearchText.isEmpty {
            let query = trimmedSearchText
            let matchesTitle = entry.title.localizedCaseInsensitiveContains(query)
            let matchesNotes = entry.notes.localizedCaseInsensitiveContains(query)
            if !matchesTitle && !matchesNotes {
                return false
            }
        }

        if let mood, entry.mood != mood {
            return false
        }

        if let category, entry.category != category {
            return false
        }

        if let status, entry.status != status {
            return false
        }

        if pinnedOnly && !entry.isPinned {
            return false
        }

        if useDateRange {
            if let startDate {
                let lowerBound = startDate.startOfDay(calendar: calendar)
                if entry.journalDate < lowerBound {
                    return false
                }
            }
            if let endDate {
                let upperBound = endDate.endOfDay(calendar: calendar)
                if entry.journalDate > upperBound {
                    return false
                }
            }
        }

        return true
    }

    /// Resets all search text and filter selections back to their defaults.
    mutating func clearAll() {
        self = JournalFilter()
    }
}

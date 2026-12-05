import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

/// Minimal, privacy-safe snapshot shared between the main app and the WidgetKit extension.
/// Never stores PINs, credentials, or complete private journal notes.
struct WidgetSnapshot: Codable, Equatable, Sendable {
    var latestMoodName: String?
    var latestMoodEmoji: String?
    var latestEntryTitle: String?
    var currentStreak: Int
    var totalEntries: Int
    var dailyPromptQuestion: String
    var hideSensitiveContent: Bool
    var accentThemeRaw: String
    var updatedAt: Date

    static let placeholder = WidgetSnapshot(
        latestMoodName: "Calm",
        latestMoodEmoji: "😌",
        latestEntryTitle: "Morning Reflection",
        currentStreak: 3,
        totalEntries: 12,
        dailyPromptQuestion: "What small, ordinary moment today quietly made your day brighter?",
        hideSensitiveContent: false,
        accentThemeRaw: "sage",
        updatedAt: Date()
    )

    static let empty = WidgetSnapshot(
        latestMoodName: nil,
        latestMoodEmoji: nil,
        latestEntryTitle: nil,
        currentStreak: 0,
        totalEntries: 0,
        dailyPromptQuestion: "What small, ordinary moment today quietly made your day brighter?",
        hideSensitiveContent: false,
        accentThemeRaw: "sage",
        updatedAt: Date()
    )
}

enum WidgetSnapshotStore {
    static let appGroupSuiteName = "group.com.dailymoodjournal.javaclient.shared"
    static let snapshotKey = "dmj.widget.snapshot.v1"

    private static var sharedDefaults: UserDefaults {
        UserDefaults(suiteName: appGroupSuiteName) ?? .standard
    }

    static func load(defaults: UserDefaults? = nil) -> WidgetSnapshot {
        let store = defaults ?? sharedDefaults
        guard let data = store.data(forKey: snapshotKey),
              let decoded = try? JSONDecoder().decode(WidgetSnapshot.self, from: data) else {
            return .empty
        }
        return decoded
    }

    static func save(_ snapshot: WidgetSnapshot, defaults: UserDefaults? = nil, reloadTimelines: Bool = true) {
        let store = defaults ?? sharedDefaults
        if let data = try? JSONEncoder().encode(snapshot) {
            store.set(data, forKey: snapshotKey)
        }
        if reloadTimelines {
            #if canImport(WidgetKit)
            WidgetCenter.shared.reloadAllTimelines()
            #endif
        }
    }

    static func buildPrivacySafeSnapshot(
        entries: [JournalEntry],
        streakStats: StreakStatistics,
        dailyPromptQuestion: String,
        hideSensitiveContent: Bool,
        accentThemeRaw: String
    ) -> WidgetSnapshot {
        let sorted = entries.sorted {
            if $0.journalDate != $1.journalDate {
                return $0.journalDate > $1.journalDate
            }
            return $0.createdAt > $1.createdAt
        }
        let latest = sorted.first
        return WidgetSnapshot(
            latestMoodName: hideSensitiveContent ? nil : latest?.mood.displayName,
            latestMoodEmoji: hideSensitiveContent ? "🔒" : latest?.mood.emoji,
            latestEntryTitle: hideSensitiveContent ? nil : latest?.title,
            currentStreak: streakStats.currentStreak,
            totalEntries: entries.count,
            dailyPromptQuestion: dailyPromptQuestion,
            hideSensitiveContent: hideSensitiveContent,
            accentThemeRaw: accentThemeRaw,
            updatedAt: Date()
        )
    }
}

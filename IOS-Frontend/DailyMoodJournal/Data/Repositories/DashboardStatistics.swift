import Foundation

struct MoodCount: Identifiable, Codable, Equatable, Sendable {
    let mood: Mood
    let emoji: String
    let count: Int

    var id: Mood { mood }
}

struct DashboardStatistics: Codable, Equatable, Sendable {
    let totalEntries: Int
    let entriesThisWeek: Int
    let publishedCount: Int
    let draftCount: Int
    let pinnedCount: Int
    let moodDistribution: [MoodCount]
    let recentEntries: [JournalEntry]

    static let empty = DashboardStatistics(
        totalEntries: 0,
        entriesThisWeek: 0,
        publishedCount: 0,
        draftCount: 0,
        pinnedCount: 0,
        moodDistribution: [],
        recentEntries: []
    )
}

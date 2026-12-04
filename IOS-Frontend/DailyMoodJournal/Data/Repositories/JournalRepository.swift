import Foundation

/// Async repository protocol implemented via `URLSession` against the Java + MySQL backend.
@MainActor
protocol JournalRepository {
    func fetchEntries(filter: JournalFilter, sortBy: JournalSortOption) async throws -> [JournalEntry]
    func fetchEntry(id: String) async throws -> JournalEntry
    func fetchDashboardStatistics(referenceDate: Date) async throws -> DashboardStatistics

    @discardableResult
    func createEntry(
        title: String,
        notes: String,
        mood: Mood,
        category: JournalCategory,
        journalDate: Date,
        status: EntryStatus,
        isPinned: Bool
    ) async throws -> JournalEntry

    @discardableResult
    func updateEntry(
        id: String,
        title: String,
        notes: String,
        mood: Mood,
        category: JournalCategory,
        journalDate: Date,
        status: EntryStatus,
        isPinned: Bool
    ) async throws -> JournalEntry

    @discardableResult
    func setPinned(_ isPinned: Bool, for id: String) async throws -> JournalEntry

    @discardableResult
    func updateStatus(_ status: EntryStatus, for id: String) async throws -> JournalEntry

    func deleteEntry(id: String) async throws
    func deleteAllEntries() async throws
}

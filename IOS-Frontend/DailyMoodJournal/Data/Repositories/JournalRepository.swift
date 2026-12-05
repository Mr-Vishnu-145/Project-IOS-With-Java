import Foundation

/// Async repository protocol implemented via `URLSession` against the Java Spring Boot + PostgreSQL backend.
@MainActor
protocol JournalRepository {
    func fetchEntries(filter: JournalFilter, sortBy: JournalSortOption) async throws -> [JournalEntry]
    func fetchEntry(id: String) async throws -> JournalEntry
    func fetchDashboardStatistics(referenceDate: Date) async throws -> DashboardStatistics
    func fetchStreakStatistics(referenceDate: Date, weeklyGoal: Int) async throws -> StreakStatistics
    func fetchMemories(referenceDate: Date) async throws -> MemoriesCollection

    @discardableResult
    func createEntry(
        title: String,
        notes: String,
        mood: Mood,
        category: JournalCategory,
        journalDate: Date,
        status: EntryStatus,
        isPinned: Bool,
        isFavorite: Bool,
        promptCategory: PromptCategory?,
        promptQuestion: String?,
        tags: [String]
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
        isPinned: Bool,
        isFavorite: Bool,
        promptCategory: PromptCategory?,
        promptQuestion: String?,
        tags: [String]
    ) async throws -> JournalEntry

    @discardableResult
    func setPinned(_ isPinned: Bool, for id: String) async throws -> JournalEntry

    @discardableResult
    func setFavorite(_ isFavorite: Bool, for id: String) async throws -> JournalEntry

    @discardableResult
    func updateStatus(_ status: EntryStatus, for id: String) async throws -> JournalEntry

    func deleteEntry(id: String) async throws
    func deleteAllEntries() async throws

    // MARK: - Reflection Prompt Responses
    func fetchReflections(category: PromptCategory?) async throws -> [ReflectionResponse]
    @discardableResult
    func createReflection(_ payload: ReflectionResponsePayload) async throws -> ReflectionResponse
    @discardableResult
    func updateReflection(id: String, payload: ReflectionResponsePayload) async throws -> ReflectionResponse
    func deleteReflection(id: String) async throws
    @discardableResult
    func attachReflection(id: String, toEntryId entryId: String) async throws -> JournalEntry
    @discardableResult
    func promoteReflectionToJournal(id: String) async throws -> JournalEntry
}

extension JournalRepository {
    @discardableResult
    func createEntry(
        title: String,
        notes: String,
        mood: Mood,
        category: JournalCategory,
        journalDate: Date,
        status: EntryStatus,
        isPinned: Bool
    ) async throws -> JournalEntry {
        try await createEntry(
            title: title,
            notes: notes,
            mood: mood,
            category: category,
            journalDate: journalDate,
            status: status,
            isPinned: isPinned,
            isFavorite: false,
            promptCategory: nil,
            promptQuestion: nil,
            tags: []
        )
    }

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
    ) async throws -> JournalEntry {
        try await updateEntry(
            id: id,
            title: title,
            notes: notes,
            mood: mood,
            category: category,
            journalDate: journalDate,
            status: status,
            isPinned: isPinned,
            isFavorite: false,
            promptCategory: nil,
            promptQuestion: nil,
            tags: []
        )
    }
}

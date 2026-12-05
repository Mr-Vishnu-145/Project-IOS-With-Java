import XCTest
import UserNotifications
@testable import DailyMoodJournal

// MARK: - Test Doubles

@MainActor
private final class InMemoryJournalRepository: JournalRepository {
    var entries: [JournalEntry] = []
    var reflections: [ReflectionResponse] = []
    var shouldThrowError: Error?

    func fetchEntries(filter: JournalFilter, sortBy: JournalSortOption) async throws -> [JournalEntry] {
        if let shouldThrowError { throw shouldThrowError }
        return entries.filter { filter.matches($0) }
    }

    func fetchEntry(id: String) async throws -> JournalEntry {
        if let shouldThrowError { throw shouldThrowError }
        guard let found = entries.first(where: { $0.id == id }) else {
            throw PersistenceError.entryNotFound
        }
        return found
    }

    func fetchDashboardStatistics(referenceDate: Date) async throws -> DashboardStatistics {
        if let shouldThrowError { throw shouldThrowError }
        return DashboardStatistics(
            totalEntries: entries.count,
            entriesThisWeek: StreakCalculator.calculate(from: entries, referenceDate: referenceDate).entriesThisWeek,
            publishedCount: entries.filter { $0.status == .published }.count,
            draftCount: entries.filter { $0.status == .draft }.count,
            pinnedCount: entries.filter { $0.isPinned }.count,
            moodDistribution: [],
            recentEntries: Array(entries.prefix(5))
        )
    }

    func fetchStreakStatistics(referenceDate: Date, weeklyGoal: Int) async throws -> StreakStatistics {
        if let shouldThrowError { throw shouldThrowError }
        return StreakCalculator.calculate(from: entries, referenceDate: referenceDate, weeklyGoal: weeklyGoal)
    }

    func fetchMemories(referenceDate: Date) async throws -> MemoriesCollection {
        if let shouldThrowError { throw shouldThrowError }
        return MemoryFilterHelper.buildCollection(from: entries, referenceDate: referenceDate)
    }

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
    ) async throws -> JournalEntry {
        if let shouldThrowError { throw shouldThrowError }
        let entry = JournalEntry(
            id: UUID().uuidString,
            title: title,
            notes: notes,
            mood: mood,
            category: category,
            journalDate: journalDate,
            createdAt: Date(),
            updatedAt: Date(),
            status: status,
            isPinned: isPinned,
            isFavorite: isFavorite,
            promptCategory: promptCategory,
            promptQuestion: promptQuestion,
            tags: tags
        )
        entries.insert(entry, at: 0)
        return entry
    }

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
    ) async throws -> JournalEntry {
        if let shouldThrowError { throw shouldThrowError }
        guard let idx = entries.firstIndex(where: { $0.id == id }) else {
            throw PersistenceError.entryNotFound
        }
        entries[idx].title = title
        entries[idx].notes = notes
        entries[idx].mood = mood
        entries[idx].category = category
        entries[idx].journalDate = journalDate
        entries[idx].status = status
        entries[idx].isPinned = isPinned
        entries[idx].isFavorite = isFavorite
        entries[idx].promptCategory = promptCategory
        entries[idx].promptQuestion = promptQuestion
        entries[idx].tags = tags
        return entries[idx]
    }

    func setPinned(_ isPinned: Bool, for id: String) async throws -> JournalEntry {
        guard let idx = entries.firstIndex(where: { $0.id == id }) else { throw PersistenceError.entryNotFound }
        entries[idx].isPinned = isPinned
        return entries[idx]
    }

    func setFavorite(_ isFavorite: Bool, for id: String) async throws -> JournalEntry {
        guard let idx = entries.firstIndex(where: { $0.id == id }) else { throw PersistenceError.entryNotFound }
        entries[idx].isFavorite = isFavorite
        return entries[idx]
    }

    func updateStatus(_ status: EntryStatus, for id: String) async throws -> JournalEntry {
        guard let idx = entries.firstIndex(where: { $0.id == id }) else { throw PersistenceError.entryNotFound }
        entries[idx].status = status
        return entries[idx]
    }

    func deleteEntry(id: String) async throws {
        entries.removeAll { $0.id == id }
    }

    func deleteAllEntries() async throws {
        entries.removeAll()
    }

    func fetchReflections(category: PromptCategory?) async throws -> [ReflectionResponse] {
        if let shouldThrowError { throw shouldThrowError }
        if let category {
            return reflections.filter { $0.promptCategory == category }
        }
        return reflections
    }

    func createReflection(_ payload: ReflectionResponsePayload) async throws -> ReflectionResponse {
        if let shouldThrowError { throw shouldThrowError }
        let words = payload.responseText.split { $0.isWhitespace }.count
        let item = ReflectionResponse(
            id: UUID().uuidString,
            promptCategory: payload.promptCategory,
            promptQuestion: payload.promptQuestion,
            responseText: payload.responseText,
            mood: payload.mood,
            reflectionDate: Date(),
            linkedEntryId: payload.linkedEntryId,
            wordCount: words,
            createdAt: Date(),
            updatedAt: Date()
        )
        reflections.insert(item, at: 0)
        return item
    }

    func updateReflection(id: String, payload: ReflectionResponsePayload) async throws -> ReflectionResponse {
        guard let idx = reflections.firstIndex(where: { $0.id == id }) else { throw PersistenceError.entryNotFound }
        reflections[idx].responseText = payload.responseText
        reflections[idx].mood = payload.mood
        reflections[idx].wordCount = payload.responseText.split { $0.isWhitespace }.count
        return reflections[idx]
    }

    func deleteReflection(id: String) async throws {
        reflections.removeAll { $0.id == id }
    }

    func attachReflection(id: String, toEntryId entryId: String) async throws -> JournalEntry {
        guard let idx = entries.firstIndex(where: { $0.id == entryId }) else { throw PersistenceError.entryNotFound }
        return entries[idx]
    }

    func promoteReflectionToJournal(id: String) async throws -> JournalEntry {
        guard let ref = reflections.first(where: { $0.id == id }) else { throw PersistenceError.entryNotFound }
        return try await createEntry(
            title: ref.promptQuestion,
            notes: ref.responseText,
            mood: ref.mood ?? .calm,
            category: .personal,
            journalDate: ref.reflectionDate,
            status: .published,
            isPinned: false,
            isFavorite: false,
            promptCategory: ref.promptCategory,
            promptQuestion: ref.promptQuestion,
            tags: []
        )
    }
}

private final class MockNotificationScheduler: NotificationCenterScheduling, @unchecked Sendable {
    var state: ReminderAuthorizationState = .authorized
    var scheduledRequests: [UNNotificationRequest] = []
    var removedIdentifiers: [String] = []

    func currentAuthorizationState() async -> ReminderAuthorizationState { state }
    func requestAuthorization() async throws -> Bool { state == .authorized }
    func schedule(_ request: UNNotificationRequest) async throws { scheduledRequests.append(request) }
    func removePendingRequests(withIdentifiers identifiers: [String]) { removedIdentifiers.append(contentsOf: identifiers) }
}

// MARK: - Test Suite

@MainActor
final class DailyMoodJournalTests: XCTestCase {

    private var suiteName: String!
    private var testDefaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "DailyMoodJournalTests.\(UUID().uuidString)"
        testDefaults = UserDefaults(suiteName: suiteName)!
    }

    override func tearDown() {
        testDefaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    private func makeDate(year: Int, month: Int, day: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    private func makeEntry(title: String = "Entry", date: Date, mood: Mood = .calm, favorite: Bool = false, status: EntryStatus = .published) -> JournalEntry {
        JournalEntry(
            id: UUID().uuidString,
            title: title,
            notes: "Reflection notes for \(title)",
            mood: mood,
            category: .personal,
            journalDate: date,
            createdAt: date,
            updatedAt: date,
            status: status,
            isPinned: false,
            isFavorite: favorite
        )
    }

    func testReflectionSavingEditingAndWordCount() async {
        let repo = InMemoryJournalRepository()
        let vm = ReflectionPromptsViewModel(repository: repo)
        vm.responseText = "Quiet morning tea by the window"
        XCTAssertEqual(vm.wordCount, 6)

        await vm.saveReflection()
        XCTAssertEqual(repo.reflections.count, 1)
        XCTAssertEqual(vm.statusMessage, "Reflection saved.")

        let saved = repo.reflections[0]
        vm.beginEditing(saved)
        vm.responseText = "Updated calm morning note"
        await vm.saveReflection()
        XCTAssertEqual(repo.reflections[0].responseText, "Updated calm morning note")
        XCTAssertEqual(repo.reflections[0].wordCount, 4)
    }

    func testStreakCalculationDeduplicatesSameDayAndHandlesYearBoundary() {
        let entries = [
            makeEntry(date: makeDate(year: 2025, month: 12, day: 31)),
            makeEntry(date: makeDate(year: 2026, month: 1, day: 1)),
            makeEntry(date: makeDate(year: 2026, month: 1, day: 1)),
            makeEntry(date: makeDate(year: 2026, month: 1, day: 2))
        ]
        let stats = StreakCalculator.calculate(
            from: entries,
            referenceDate: makeDate(year: 2026, month: 1, day: 2),
            weeklyGoal: 4
        )
        XCTAssertEqual(stats.currentStreak, 3)
        XCTAssertEqual(stats.longestStreak, 3)
        XCTAssertEqual(stats.totalActiveDays, 3)
        XCTAssertTrue(stats.todayLogged)
    }

    func testCalendarSelectionAndMoodSummary() async {
        let repo = InMemoryJournalRepository()
        let targetDate = makeDate(year: 2026, month: 12, day: 5)
        repo.entries = [
            makeEntry(title: "Morning", date: targetDate, mood: .calm),
            makeEntry(title: "Evening", date: targetDate, mood: .grateful)
        ]
        let vm = MoodCalendarViewModel(repository: repo)
        await vm.loadEntries()
        vm.selectDate(targetDate)

        XCTAssertEqual(vm.selectedDayEntries.count, 2)
        XCTAssertEqual(vm.selectedDayMoodSummary.count, 2)
    }

    func testThemeManagerPersistenceAndReset() {
        let manager = ThemeManager(userDefaults: testDefaults)
        manager.accentTheme = .lavender
        manager.appearancePreference = .dark
        manager.textSizePreference = .large
        manager.reduceMotionOverride = true

        let reloaded = ThemeManager(userDefaults: testDefaults)
        XCTAssertEqual(reloaded.accentTheme, .lavender)
        XCTAssertEqual(reloaded.appearancePreference, .dark)
        XCTAssertEqual(reloaded.textSizePreference, .large)
        XCTAssertTrue(reloaded.reduceMotionOverride)

        reloaded.resetToDefaults()
        XCTAssertEqual(reloaded.accentTheme, .sage)
        XCTAssertEqual(reloaded.appearancePreference, .system)
        XCTAssertFalse(reloaded.reduceMotionOverride)
    }

    func testMemoryCollectionLeapYearAndFavoritePersistence() async {
        let repo = InMemoryJournalRepository()
        let leapEntry = makeEntry(title: "Leap Memory", date: makeDate(year: 2024, month: 2, day: 29), favorite: true)
        repo.entries = [leapEntry]

        let vm = MemoriesViewModel(repository: repo, userDefaults: testDefaults)
        await vm.loadMemories(referenceDate: makeDate(year: 2026, month: 2, day: 28))
        XCTAssertEqual(vm.collection.onThisDay.count, 1)
        XCTAssertEqual(vm.collection.favorites.count, 1)

        await vm.toggleFavorite(for: leapEntry)
        XCTAssertEqual(repo.entries[0].isFavorite, false)
    }

    func testReminderSchedulingAndQuietHoursValidation() async {
        let scheduler = MockNotificationScheduler()
        let manager = ReminderManager(scheduler: scheduler, userDefaults: testDefaults)
        manager.isEnabled = true
        manager.selectedWeekdays = [2, 4, 6]
        manager.quietHoursEnabled = true
        manager.quietStartTime = Calendar.current.date(from: DateComponents(hour: 22, minute: 0))!
        manager.quietEndTime = Calendar.current.date(from: DateComponents(hour: 7, minute: 0))!
        manager.reminderTime = Calendar.current.date(from: DateComponents(hour: 23, minute: 0))!

        await manager.saveAndApplySchedule()
        XCTAssertNotNil(manager.errorMessage)
        XCTAssertTrue(scheduler.scheduledRequests.isEmpty)

        manager.reminderTime = Calendar.current.date(from: DateComponents(hour: 20, minute: 0))!
        await manager.saveAndApplySchedule()
        XCTAssertNil(manager.errorMessage)
        XCTAssertEqual(scheduler.scheduledRequests.count, 3)

        manager.isEnabled = false
        await manager.saveAndApplySchedule()
        XCTAssertGreaterThanOrEqual(scheduler.removedIdentifiers.count, 7)
    }

    func testExportServiceJSONAndPDFGeneration() throws {
        let entries = [
            makeEntry(title: "Published One", date: Date(), status: .published),
            makeEntry(title: "Draft Two", date: Date(), status: .draft)
        ]

        let jsonURL = try JournalExportService.generateExportFile(from: entries, format: .json, includeDrafts: false)
        let jsonData = try Data(contentsOf: jsonURL)
        let jsonDecoder = JSONDecoder()
        jsonDecoder.dateDecodingStrategy = .iso8601
        let decoded = try jsonDecoder.decode(JournalExportPackage.self, from: jsonData)
        XCTAssertEqual(decoded.entryCount, 1)

        let pdfURL = try JournalExportService.generateExportFile(from: entries, format: .pdf, includeDrafts: true)
        let pdfData = try Data(contentsOf: pdfURL)
        XCTAssertEqual(String(data: pdfData.prefix(4), encoding: .ascii), "%PDF")
    }

    func testWidgetSnapshotRedactsSensitiveDetailsWhenConfigured() {
        let entry = makeEntry(title: "Very Private Note", date: Date(), mood: .anxious)
        let streak = StreakCalculator.calculate(from: [entry])
        let snap = WidgetSnapshotStore.buildPrivacySafeSnapshot(
            entries: [entry],
            streakStats: streak,
            dailyPromptQuestion: "What matters today?",
            hideSensitiveContent: true,
            accentThemeRaw: "lavender"
        )
        XCTAssertNil(snap.latestMoodName)
        XCTAssertNil(snap.latestEntryTitle)
        XCTAssertEqual(snap.latestMoodEmoji, "🔒")
        XCTAssertEqual(snap.currentStreak, 1)
    }

    func testEditorValidationAndErrorStateRegression() async {
        let repo = InMemoryJournalRepository()
        repo.shouldThrowError = APIError.serverError("Network unavailable")
        let vm = JournalEditorViewModel(mode: .create, repository: repo)

        let emptyResult = await vm.save()
        XCTAssertFalse(emptyResult)
        XCTAssertNotNil(vm.validationErrorMessage)

        vm.title = "Valid Title"
        vm.notes = "Valid Notes"
        let serverErrorResult = await vm.save()
        XCTAssertFalse(serverErrorResult)
        XCTAssertEqual(vm.saveErrorMessage, "Network unavailable")
    }
}

import Foundation

enum APIError: LocalizedError {
    case invalidURL
    case serverError(String)
    case decodingError(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid backend server URL."
        case .serverError(let message):
            return message
        case .decodingError(let reason):
            return "Failed to parse server response: \(reason)"
        }
    }
}

private struct ServerErrorPayload: Decodable {
    let message: String?
    let error: String?
}

/// Connects the SwiftUI MVVM frontend to the Java Spring Boot + PostgreSQL REST API.
@MainActor
final class RemoteJournalRepository: JournalRepository {

    private let baseURL: URL
    private let reflectionsBaseURL: URL
    private let session: URLSession
    private let notificationCenter: NotificationCenter
    private let decoder: JSONDecoder
    private let encoder: JSONEncoder
    private let accessTokenProvider: (@MainActor () -> String?)?
    private let tokenRefreshHandler: (@MainActor () async throws -> String)?

    /// Formats and parses date-only fields (`yyyy-MM-dd`) using the user's local calendar timezone
    /// so streak, calendar, and memory dates never shift across midnight due to UTC offsets.
    static let dateOnlyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone.current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let isoWithFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let isoBasic: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    init(
        baseURL: URL = AppConfiguration.apiBaseURL,
        reflectionsBaseURL: URL = AppConfiguration.reflectionsBaseURL,
        session: URLSession = .shared,
        notificationCenter: NotificationCenter = .default,
        accessTokenProvider: (@MainActor () -> String?)? = nil,
        tokenRefreshHandler: (@MainActor () async throws -> String)? = nil
    ) {
        self.baseURL = baseURL
        self.reflectionsBaseURL = reflectionsBaseURL
        self.session = session
        self.notificationCenter = notificationCenter
        self.accessTokenProvider = accessTokenProvider
        self.tokenRefreshHandler = tokenRefreshHandler
        self.encoder = JSONEncoder()

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let str = try container.decode(String.self)

            if str.count == 10, let dateOnly = Self.dateOnlyFormatter.date(from: str) {
                return dateOnly
            }
            if let dt = Self.isoWithFractional.date(from: str) ?? Self.isoBasic.date(from: str) {
                return dt
            }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unrecognized date format: \(str)")
        }
        self.decoder = decoder
    }

    // MARK: - Journal Queries

    func fetchEntries(
        filter: JournalFilter = JournalFilter(),
        sortBy: JournalSortOption = .newestFirst
    ) async throws -> [JournalEntry] {
        var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)
        var items: [URLQueryItem] = [URLQueryItem(name: "sortBy", value: sortBy.rawValue)]

        let q = filter.trimmedSearchText
        if !q.isEmpty { items.append(URLQueryItem(name: "query", value: q)) }
        if let mood = filter.mood { items.append(URLQueryItem(name: "mood", value: mood.rawValue)) }
        if let category = filter.category { items.append(URLQueryItem(name: "category", value: category.rawValue)) }
        if let status = filter.status { items.append(URLQueryItem(name: "status", value: status.rawValue)) }
        if filter.pinnedOnly { items.append(URLQueryItem(name: "pinnedOnly", value: "true")) }
        if filter.useDateRange {
            if let start = filter.startDate {
                items.append(URLQueryItem(name: "startDate", value: Self.dateOnlyFormatter.string(from: start)))
            }
            if let end = filter.endDate {
                items.append(URLQueryItem(name: "endDate", value: Self.dateOnlyFormatter.string(from: end)))
            }
        }
        components?.queryItems = items

        guard let url = components?.url else { throw APIError.invalidURL }
        let entries = try await perform(URLRequest(url: url), decode: [JournalEntry].self)
        if !filter.hasActiveFilters {
            syncWidgetSnapshot(entries: entries)
        }
        return entries
    }

    func fetchEntry(id: String) async throws -> JournalEntry {
        let url = baseURL.appendingPathComponent(id)
        return try await perform(URLRequest(url: url), decode: JournalEntry.self)
    }

    func fetchDashboardStatistics(referenceDate: Date = Date()) async throws -> DashboardStatistics {
        var components = URLComponents(url: baseURL.appendingPathComponent("dashboard"), resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "referenceDate", value: Self.dateOnlyFormatter.string(from: referenceDate))
        ]
        guard let url = components?.url else { throw APIError.invalidURL }
        return try await perform(URLRequest(url: url), decode: DashboardStatistics.self)
    }

    func fetchStreakStatistics(
        referenceDate: Date = Date(),
        weeklyGoal: Int = AppConfiguration.defaultWeeklyGoal
    ) async throws -> StreakStatistics {
        var components = URLComponents(url: baseURL.appendingPathComponent("streaks"), resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "referenceDate", value: Self.dateOnlyFormatter.string(from: referenceDate)),
            URLQueryItem(name: "weeklyGoal", value: "\(weeklyGoal)")
        ]
        guard let url = components?.url else { throw APIError.invalidURL }
        return try await perform(URLRequest(url: url), decode: StreakStatistics.self)
    }

    func fetchMemories(referenceDate: Date = Date()) async throws -> MemoriesCollection {
        var components = URLComponents(url: baseURL.appendingPathComponent("memories"), resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "referenceDate", value: Self.dateOnlyFormatter.string(from: referenceDate))
        ]
        guard let url = components?.url else { throw APIError.invalidURL }
        return try await perform(URLRequest(url: url), decode: MemoriesCollection.self)
    }

    // MARK: - Journal Mutations

    @discardableResult
    func createEntry(
        title: String,
        notes: String,
        mood: Mood,
        category: JournalCategory,
        journalDate: Date,
        status: EntryStatus,
        isPinned: Bool,
        isFavorite: Bool = false,
        promptCategory: PromptCategory? = nil,
        promptQuestion: String? = nil,
        tags: [String] = []
    ) async throws -> JournalEntry {
        let payload = JournalEntryPayload(
            title: title,
            notes: notes,
            mood: mood,
            category: category,
            journalDate: Self.dateOnlyFormatter.string(from: journalDate),
            status: status,
            isPinned: isPinned,
            isFavorite: isFavorite,
            promptCategory: promptCategory,
            promptQuestion: promptQuestion,
            tags: tags
        )
        var request = URLRequest(url: baseURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try encoder.encode(payload)

        let created = try await perform(request, decode: JournalEntry.self)
        notifyDataChanged()
        return created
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
        isPinned: Bool,
        isFavorite: Bool = false,
        promptCategory: PromptCategory? = nil,
        promptQuestion: String? = nil,
        tags: [String] = []
    ) async throws -> JournalEntry {
        let payload = JournalEntryPayload(
            title: title,
            notes: notes,
            mood: mood,
            category: category,
            journalDate: Self.dateOnlyFormatter.string(from: journalDate),
            status: status,
            isPinned: isPinned,
            isFavorite: isFavorite,
            promptCategory: promptCategory,
            promptQuestion: promptQuestion,
            tags: tags
        )
        var request = URLRequest(url: baseURL.appendingPathComponent(id))
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try encoder.encode(payload)

        let updated = try await perform(request, decode: JournalEntry.self)
        notifyDataChanged()
        return updated
    }

    @discardableResult
    func setPinned(_ isPinned: Bool, for id: String) async throws -> JournalEntry {
        var request = URLRequest(url: baseURL.appendingPathComponent(id).appendingPathComponent("pin"))
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["pinned": isPinned])

        let updated = try await perform(request, decode: JournalEntry.self)
        notifyDataChanged()
        return updated
    }

    @discardableResult
    func setFavorite(_ isFavorite: Bool, for id: String) async throws -> JournalEntry {
        var request = URLRequest(url: baseURL.appendingPathComponent(id).appendingPathComponent("favorite"))
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["favorite": isFavorite])

        let updated = try await perform(request, decode: JournalEntry.self)
        notifyDataChanged()
        return updated
    }

    @discardableResult
    func updateStatus(_ status: EntryStatus, for id: String) async throws -> JournalEntry {
        var request = URLRequest(url: baseURL.appendingPathComponent(id).appendingPathComponent("status"))
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["status": status.rawValue])

        let updated = try await perform(request, decode: JournalEntry.self)
        notifyDataChanged()
        return updated
    }

    func deleteEntry(id: String) async throws {
        var request = URLRequest(url: baseURL.appendingPathComponent(id))
        request.httpMethod = "DELETE"
        try await performNoContent(request)
        notifyDataChanged()
    }

    func deleteAllEntries() async throws {
        var request = URLRequest(url: baseURL)
        request.httpMethod = "DELETE"
        try await performNoContent(request)
        WidgetSnapshotStore.save(.empty)
        notifyDataChanged()
    }

    // MARK: - Reflection Prompts API

    func fetchReflections(category: PromptCategory? = nil) async throws -> [ReflectionResponse] {
        var components = URLComponents(url: reflectionsBaseURL, resolvingAgainstBaseURL: false)
        if let category {
            components?.queryItems = [URLQueryItem(name: "category", value: category.rawValue)]
        }
        guard let url = components?.url else { throw APIError.invalidURL }
        return try await perform(URLRequest(url: url), decode: [ReflectionResponse].self)
    }

    @discardableResult
    func createReflection(_ payload: ReflectionResponsePayload) async throws -> ReflectionResponse {
        var request = URLRequest(url: reflectionsBaseURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try encoder.encode(payload)
        let created = try await perform(request, decode: ReflectionResponse.self)
        notifyReflectionChanged()
        return created
    }

    @discardableResult
    func updateReflection(id: String, payload: ReflectionResponsePayload) async throws -> ReflectionResponse {
        var request = URLRequest(url: reflectionsBaseURL.appendingPathComponent(id))
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try encoder.encode(payload)
        let updated = try await perform(request, decode: ReflectionResponse.self)
        notifyReflectionChanged()
        return updated
    }

    func deleteReflection(id: String) async throws {
        var request = URLRequest(url: reflectionsBaseURL.appendingPathComponent(id))
        request.httpMethod = "DELETE"
        try await performNoContent(request)
        notifyReflectionChanged()
    }

    @discardableResult
    func attachReflection(id: String, toEntryId entryId: String) async throws -> JournalEntry {
        let url = reflectionsBaseURL.appendingPathComponent(id).appendingPathComponent("attach").appendingPathComponent(entryId)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        let updated = try await perform(request, decode: JournalEntry.self)
        notifyReflectionChanged()
        notifyDataChanged()
        return updated
    }

    @discardableResult
    func promoteReflectionToJournal(id: String) async throws -> JournalEntry {
        let url = reflectionsBaseURL.appendingPathComponent(id).appendingPathComponent("promote")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        let created = try await perform(request, decode: JournalEntry.self)
        notifyReflectionChanged()
        notifyDataChanged()
        return created
    }

    // MARK: - Widget Snapshot Sync

    private func syncWidgetSnapshot(entries: [JournalEntry]) {
        let defaults = UserDefaults.standard
        let goal = defaults.object(forKey: AppConfiguration.StorageKeys.weeklyGoalTarget) as? Int ?? AppConfiguration.defaultWeeklyGoal
        let hideSensitive = defaults.bool(forKey: AppConfiguration.StorageKeys.hideSensitiveWidgetContent)
        let accentRaw = defaults.string(forKey: AppConfiguration.StorageKeys.accentTheme) ?? AppAccentTheme.sage.rawValue
        let streak = StreakCalculator.calculate(from: entries, weeklyGoal: goal)
        let prompt = PromptCatalog.dailyPrompt()
        let snapshot = WidgetSnapshotStore.buildPrivacySafeSnapshot(
            entries: entries,
            streakStats: streak,
            dailyPromptQuestion: prompt.question,
            hideSensitiveContent: hideSensitive,
            accentThemeRaw: accentRaw
        )
        WidgetSnapshotStore.save(snapshot)
    }

    // MARK: - HTTP Helpers

    private func perform<T: Decodable>(_ request: URLRequest, decode type: T.Type) async throws -> T {
        let (data, response) = try await executeWithAuth(request)
        try validateHTTPResponse(response, data: data)
        do {
            return try decoder.decode(type, from: data)
        } catch {
            throw APIError.decodingError(error.localizedDescription)
        }
    }

    private func performNoContent(_ request: URLRequest) async throws {
        let (data, response) = try await executeWithAuth(request)
        try validateHTTPResponse(response, data: data)
    }

    private func executeWithAuth(_ original: URLRequest) async throws -> (Data, URLResponse) {
        var authorized = original
        if let token = accessTokenProvider?(), !token.isEmpty {
            authorized.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        let (data, response) = try await session.data(for: authorized)

        if let http = response as? HTTPURLResponse, http.statusCode == 401 {
            if let refreshHandler = tokenRefreshHandler {
                do {
                    let newToken = try await refreshHandler()
                    var retried = original
                    retried.setValue("Bearer \(newToken)", forHTTPHeaderField: "Authorization")
                    return try await session.data(for: retried)
                } catch {
                    notificationCenter.post(name: AppConfiguration.authSessionDidExpireNotification, object: nil)
                }
            } else {
                notificationCenter.post(name: AppConfiguration.authSessionDidExpireNotification, object: nil)
            }
        }
        return (data, response)
    }

    private func validateHTTPResponse(_ response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else {
            throw APIError.serverError("Invalid response from server.")
        }
        guard (200...299).contains(http.statusCode) else {
            if let parsed = try? decoder.decode(ServerErrorPayload.self, from: data),
               let message = parsed.message ?? parsed.error {
                throw APIError.serverError(message)
            }
            throw APIError.serverError("Server returned status \(http.statusCode).")
        }
    }

    private func notifyDataChanged() {
        notificationCenter.post(name: AppConfiguration.journalDataDidChangeNotification, object: nil)
    }

    private func notifyReflectionChanged() {
        notificationCenter.post(name: AppConfiguration.reflectionDataDidChangeNotification, object: nil)
    }
}

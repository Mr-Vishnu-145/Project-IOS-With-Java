import Foundation

enum APIError: LocalizedError, Equatable {
    case invalidURL
    case validation(String)
    case unauthorized(String)
    case forbidden(String)
    case notFound(String)
    case conflict(String)
    case rateLimited(String)
    case offline(String)
    case timeout(String)
    case serverError(String)
    case decodingError(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid backend server URL."
        case .validation(let message),
             .unauthorized(let message),
             .forbidden(let message),
             .notFound(let message),
             .conflict(let message),
             .rateLimited(let message),
             .offline(let message),
             .timeout(let message),
             .serverError(let message):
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
        let safeID = try validateResourceID(id)
        let url = baseURL.appendingPathComponent(safeID)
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
        let safeID = try validateResourceID(id)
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
        var request = URLRequest(url: baseURL.appendingPathComponent(safeID))
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try encoder.encode(payload)

        let updated = try await perform(request, decode: JournalEntry.self)
        notifyDataChanged()
        return updated
    }

    @discardableResult
    func setPinned(_ isPinned: Bool, for id: String) async throws -> JournalEntry {
        let safeID = try validateResourceID(id)
        var request = URLRequest(url: baseURL.appendingPathComponent(safeID).appendingPathComponent("pin"))
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["pinned": isPinned])

        let updated = try await perform(request, decode: JournalEntry.self)
        notifyDataChanged()
        return updated
    }

    @discardableResult
    func setFavorite(_ isFavorite: Bool, for id: String) async throws -> JournalEntry {
        let safeID = try validateResourceID(id)
        var request = URLRequest(url: baseURL.appendingPathComponent(safeID).appendingPathComponent("favorite"))
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["favorite": isFavorite])

        let updated = try await perform(request, decode: JournalEntry.self)
        notifyDataChanged()
        return updated
    }

    @discardableResult
    func updateStatus(_ status: EntryStatus, for id: String) async throws -> JournalEntry {
        let safeID = try validateResourceID(id)
        var request = URLRequest(url: baseURL.appendingPathComponent(safeID).appendingPathComponent("status"))
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["status": status.rawValue])

        let updated = try await perform(request, decode: JournalEntry.self)
        notifyDataChanged()
        return updated
    }

    func deleteEntry(id: String) async throws {
        let safeID = try validateResourceID(id)
        var request = URLRequest(url: baseURL.appendingPathComponent(safeID))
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
        let safeID = try validateResourceID(id)
        var request = URLRequest(url: reflectionsBaseURL.appendingPathComponent(safeID))
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try encoder.encode(payload)
        let updated = try await perform(request, decode: ReflectionResponse.self)
        notifyReflectionChanged()
        return updated
    }

    func deleteReflection(id: String) async throws {
        let safeID = try validateResourceID(id)
        var request = URLRequest(url: reflectionsBaseURL.appendingPathComponent(safeID))
        request.httpMethod = "DELETE"
        try await performNoContent(request)
        notifyReflectionChanged()
    }

    @discardableResult
    func attachReflection(id: String, toEntryId entryId: String) async throws -> JournalEntry {
        let safeID = try validateResourceID(id)
        let safeEntryID = try validateResourceID(entryId)
        let url = reflectionsBaseURL.appendingPathComponent(safeID).appendingPathComponent("attach").appendingPathComponent(safeEntryID)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        let updated = try await perform(request, decode: JournalEntry.self)
        notifyReflectionChanged()
        notifyDataChanged()
        return updated
    }

    @discardableResult
    func promoteReflectionToJournal(id: String) async throws -> JournalEntry {
        let safeID = try validateResourceID(id)
        let url = reflectionsBaseURL.appendingPathComponent(safeID).appendingPathComponent("promote")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        let created = try await perform(request, decode: JournalEntry.self)
        notifyReflectionChanged()
        notifyDataChanged()
        return created
    }

    // MARK: - Widget Snapshot Sync

    private func syncWidgetSnapshot(entries: [JournalEntry]) {
        guard let token = accessTokenProvider?(), !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return
        }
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

    private func validateResourceID(_ id: String) throws -> String {
        let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("/"), !trimmed.contains("..") else {
            throw APIError.validation("Invalid item identifier.")
        }
        return trimmed
    }

    private func perform<T: Decodable>(_ request: URLRequest, decode type: T.Type) async throws -> T {
        let (data, response) = try await executeWithAuth(request)
        try validateHTTPResponse(response, data: data)
        do {
            return try decoder.decode(type, from: data)
        } catch {
            throw APIError.decodingError("The server returned data in an unexpected format.")
        }
    }

    private func performNoContent(_ request: URLRequest) async throws {
        let (data, response) = try await executeWithAuth(request)
        try validateHTTPResponse(response, data: data)
    }

    private func executeWithAuth(_ original: URLRequest) async throws -> (Data, URLResponse) {
        var authorized = original
        authorized.timeoutInterval = 20

        guard let token = accessTokenProvider?(),
              !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            notificationCenter.post(name: AppConfiguration.authSessionDidExpireNotification, object: nil)
            throw APIError.unauthorized("Your session has expired. Please sign in again.")
        }
        authorized.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await sendRequest(authorized)

        if let http = response as? HTTPURLResponse, http.statusCode == 401 {
            guard let refreshHandler = tokenRefreshHandler else {
                notificationCenter.post(name: AppConfiguration.authSessionDidExpireNotification, object: nil)
                return (data, response)
            }

            let newToken: String
            do {
                newToken = try await refreshHandler()
            } catch let authError as AuthError where authError.isNetworkCondition {
                throw APIError.offline(authError.localizedDescription)
            } catch {
                notificationCenter.post(name: AppConfiguration.authSessionDidExpireNotification, object: nil)
                return (data, response)
            }

            var retried = original
            retried.timeoutInterval = 20
            retried.setValue("Bearer \(newToken)", forHTTPHeaderField: "Authorization")
            let (retryData, retryResponse) = try await sendRequest(retried)
            if let retryHTTP = retryResponse as? HTTPURLResponse, retryHTTP.statusCode == 401 {
                notificationCenter.post(name: AppConfiguration.authSessionDidExpireNotification, object: nil)
            }
            return (retryData, retryResponse)
        }
        return (data, response)
    }

    private func sendRequest(_ request: URLRequest) async throws -> (Data, URLResponse) {
        do {
            return try await session.data(for: request)
        } catch let urlError as URLError {
            switch urlError.code {
            case .timedOut:
                throw APIError.timeout("The request timed out. Please try again.")
            case .notConnectedToInternet, .networkConnectionLost, .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed:
                throw APIError.offline("You appear to be offline. Please check your internet connection.")
            default:
                throw APIError.offline("Unable to reach the server. Please try again.")
            }
        } catch let apiError as APIError {
            throw apiError
        } catch {
            throw APIError.offline("Unable to reach the server. Please try again.")
        }
    }

    private func validateHTTPResponse(_ response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else {
            throw APIError.serverError("Invalid response from server.")
        }
        guard (200...299).contains(http.statusCode) else {
            let parsed = try? decoder.decode(ServerErrorPayload.self, from: data)
            let serverMessage = parsed?.message ?? parsed?.error

            switch http.statusCode {
            case 400:
                throw APIError.validation(serverMessage ?? "Please check your input and try again.")
            case 401:
                throw APIError.unauthorized(serverMessage ?? "Your session has expired. Please sign in again.")
            case 403:
                throw APIError.forbidden(serverMessage ?? "You do not have permission to access this resource.")
            case 404:
                throw APIError.notFound(serverMessage ?? "The requested item could not be found.")
            case 409:
                throw APIError.conflict(serverMessage ?? "This action conflicts with the current item state.")
            case 429:
                throw APIError.rateLimited(serverMessage ?? "Too many requests. Please wait a moment and try again.")
            case 500...599:
                throw APIError.serverError("A server error occurred (\(http.statusCode)). Please try again later.")
            default:
                throw APIError.serverError(serverMessage ?? "Request failed (\(http.statusCode)). Please try again.")
            }
        }
    }

    private func notifyDataChanged() {
        notificationCenter.post(name: AppConfiguration.journalDataDidChangeNotification, object: nil)
    }

    private func notifyReflectionChanged() {
        notificationCenter.post(name: AppConfiguration.reflectionDataDidChangeNotification, object: nil)
    }
}

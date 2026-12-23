import Foundation
import SwiftUI

private struct AIServerErrorPayload: Decodable {
    let message: String?
    let error: String?
}

/// Shared authenticated HTTP executor for all `/api/ai/**` requests.
/// Reuses the app's existing access-token provider and single-flight refresh handler.
@MainActor
final class AuthenticatedAIHTTPClient {

    let baseURL: URL
    private let session: URLSession
    private let notificationCenter: NotificationCenter
    private let accessTokenProvider: (@MainActor () -> String?)?
    private let tokenRefreshHandler: (@MainActor () async throws -> String)?
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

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
        baseURL: URL = AppConfiguration.aiBaseURL,
        session: URLSession = .shared,
        notificationCenter: NotificationCenter = .default,
        accessTokenProvider: (@MainActor () -> String?)? = nil,
        tokenRefreshHandler: (@MainActor () async throws -> String)? = nil
    ) {
        self.baseURL = baseURL
        self.session = session
        self.notificationCenter = notificationCenter
        self.accessTokenProvider = accessTokenProvider
        self.tokenRefreshHandler = tokenRefreshHandler
        self.encoder = JSONEncoder()

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let str = try container.decode(String.self)
            if let dt = Self.isoWithFractional.date(from: str) ?? Self.isoBasic.date(from: str) {
                return dt
            }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid date: \(str)")
        }
        self.decoder = decoder
    }

    func encodeBody<Body: Encodable>(_ body: Body) throws -> Data {
        try encoder.encode(body)
    }

    func perform<Response: Decodable>(_ request: URLRequest, decode type: Response.Type) async throws -> Response {
        let (data, response) = try await executeWithAuth(request)
        try validateHTTPResponse(response, data: data)
        do {
            return try decoder.decode(type, from: data)
        } catch {
            throw AIServiceError.decodingError("unexpected payload")
        }
    }

    func performNoContent(_ request: URLRequest) async throws {
        let (data, response) = try await executeWithAuth(request)
        try validateHTTPResponse(response, data: data)
    }

    func validateNonEmptyIdentifier(_ raw: String) throws -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("/"), !trimmed.contains("..") else {
            throw AIServiceError.validation("Invalid item identifier.")
        }
        return trimmed
    }

    private func executeWithAuth(_ original: URLRequest) async throws -> (Data, URLResponse) {
        var authorized = original
        authorized.timeoutInterval = 35

        guard let token = accessTokenProvider?(),
              !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            notificationCenter.post(name: AppConfiguration.authSessionDidExpireNotification, object: nil)
            throw AIServiceError.unauthorized("Your session has expired. Please sign in again.")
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
                throw AIServiceError.offline(authError.localizedDescription)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                notificationCenter.post(name: AppConfiguration.authSessionDidExpireNotification, object: nil)
                return (data, response)
            }

            var retried = original
            retried.timeoutInterval = 35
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
        } catch is CancellationError {
            throw CancellationError()
        } catch let urlError as URLError where urlError.code == .cancelled {
            throw CancellationError()
        } catch let urlError as URLError {
            switch urlError.code {
            case .timedOut:
                throw AIServiceError.timeout("The AI assistant took too long to respond. Please try again.")
            case .notConnectedToInternet, .networkConnectionLost, .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed:
                throw AIServiceError.offline("You appear to be offline. Please check your internet connection.")
            default:
                throw AIServiceError.offline("Unable to reach the server right now. Please try again.")
            }
        } catch let aiError as AIServiceError {
            throw aiError
        } catch {
            throw AIServiceError.offline("Unable to reach the server right now. Please try again.")
        }
    }

    private func validateHTTPResponse(_ response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else {
            throw AIServiceError.serverError("Invalid response from server.")
        }
        guard (200...299).contains(http.statusCode) else {
            let parsed = try? decoder.decode(AIServerErrorPayload.self, from: data)
            let serverMessage = parsed?.message ?? parsed?.error

            switch http.statusCode {
            case 400, 422:
                throw AIServiceError.validation(serverMessage ?? "Please check your message and try again.")
            case 401:
                throw AIServiceError.unauthorized(serverMessage ?? "Your session has expired. Please sign in again.")
            case 403:
                throw AIServiceError.forbidden(serverMessage ?? "You do not have permission to perform this AI action.")
            case 404:
                throw AIServiceError.notFound(serverMessage ?? "The requested AI item could not be found.")
            case 409:
                throw AIServiceError.conflict(serverMessage ?? "This action conflicts with an existing record.")
            case 429:
                throw AIServiceError.rateLimited(serverMessage ?? "AI rate limit reached. Please wait a moment and try again.")
            case 503:
                throw AIServiceError.serviceUnavailable(serverMessage ?? "IOS AI is currently unavailable. Please try again shortly.")
            case 500...599:
                throw AIServiceError.serverError("An AI server error occurred (\(http.statusCode)). Please try again later.")
            default:
                throw AIServiceError.serverError(serverMessage ?? "AI request failed (\(http.statusCode)).")
            }
        }
    }
}

@MainActor
protocol AIChatServicing: AnyObject {
    func sendMessage(conversationId: UUID?, message: String) async throws -> AIChatResponse
    func listConversations(status: AIConversationStatus?, page: Int, size: Int) async throws -> AIPageResponse<AIConversation>
    func getConversation(id: UUID) async throws -> AIConversation
    func listMessages(conversationId: UUID, page: Int, size: Int) async throws -> AIPageResponse<AIMessage>
    func updateConversation(id: UUID, title: String?, status: AIConversationStatus?) async throws -> AIConversation
    func deleteConversation(id: UUID) async throws
    func submitFeedback(conversationId: UUID?, messageId: UUID, rating: AIFeedbackRating, comment: String?) async throws -> AIFeedbackResponse
    func analyseJournalEntry(entryId: String, refresh: Bool) async throws -> AIJournalAnalysis
    func fetchJournalInsights() async throws -> AIJournalInsights
}

@MainActor
final class RemoteAIChatService: AIChatServicing {

    private let client: AuthenticatedAIHTTPClient

    init(client: AuthenticatedAIHTTPClient) {
        self.client = client
    }

    func sendMessage(conversationId: UUID?, message: String) async throws -> AIChatResponse {
        var request = URLRequest(url: client.baseURL.appendingPathComponent("chat"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try client.encodeBody(AIChatRequest(conversationId: conversationId, message: message))
        return try await client.perform(request, decode: AIChatResponse.self)
    }

    func listConversations(
        status: AIConversationStatus? = nil,
        page: Int = 0,
        size: Int = 20
    ) async throws -> AIPageResponse<AIConversation> {
        var components = URLComponents(
            url: client.baseURL.appendingPathComponent("conversations"),
            resolvingAgainstBaseURL: false
        )
        var queryItems = [
            URLQueryItem(name: "page", value: "\(page)"),
            URLQueryItem(name: "size", value: "\(size)")
        ]
        if let status {
            queryItems.append(URLQueryItem(name: "status", value: status.rawValue))
        }
        components?.queryItems = queryItems
        guard let url = components?.url else { throw AIServiceError.invalidURL }
        return try await client.perform(URLRequest(url: url), decode: AIPageResponse<AIConversation>.self)
    }

    func getConversation(id: UUID) async throws -> AIConversation {
        let url = client.baseURL.appendingPathComponent("conversations").appendingPathComponent(id.uuidString)
        return try await client.perform(URLRequest(url: url), decode: AIConversation.self)
    }

    func listMessages(
        conversationId: UUID,
        page: Int = 0,
        size: Int = 50
    ) async throws -> AIPageResponse<AIMessage> {
        let endpoint = client.baseURL
            .appendingPathComponent("conversations")
            .appendingPathComponent(conversationId.uuidString)
            .appendingPathComponent("messages")
        var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "page", value: "\(page)"),
            URLQueryItem(name: "size", value: "\(size)")
        ]
        guard let url = components?.url else { throw AIServiceError.invalidURL }
        return try await client.perform(URLRequest(url: url), decode: AIPageResponse<AIMessage>.self)
    }

    func updateConversation(
        id: UUID,
        title: String?,
        status: AIConversationStatus?
    ) async throws -> AIConversation {
        let url = client.baseURL.appendingPathComponent("conversations").appendingPathComponent(id.uuidString)
        var request = URLRequest(url: url)
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try client.encodeBody(AIConversationUpdateRequest(title: title, status: status))
        return try await client.perform(request, decode: AIConversation.self)
    }

    func deleteConversation(id: UUID) async throws {
        let url = client.baseURL.appendingPathComponent("conversations").appendingPathComponent(id.uuidString)
        var request = URLRequest(url: url)
        request.httpMethod = "DELETE"
        try await client.performNoContent(request)
    }

    func submitFeedback(
        conversationId: UUID?,
        messageId: UUID,
        rating: AIFeedbackRating,
        comment: String?
    ) async throws -> AIFeedbackResponse {
        var request = URLRequest(url: client.baseURL.appendingPathComponent("feedback"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try client.encodeBody(
            AIFeedbackRequest(conversationId: conversationId, messageId: messageId, rating: rating, comment: comment)
        )
        return try await client.perform(request, decode: AIFeedbackResponse.self)
    }

    func analyseJournalEntry(entryId: String, refresh: Bool = false) async throws -> AIJournalAnalysis {
        let safeID = try client.validateNonEmptyIdentifier(entryId)
        let endpoint = client.baseURL
            .appendingPathComponent("journal")
            .appendingPathComponent(safeID)
            .appendingPathComponent("analyse")
        var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)
        components?.queryItems = [URLQueryItem(name: "refresh", value: refresh ? "true" : "false")]
        guard let url = components?.url else { throw AIServiceError.invalidURL }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        return try await client.perform(request, decode: AIJournalAnalysis.self)
    }

    func fetchJournalInsights() async throws -> AIJournalInsights {
        let url = client.baseURL.appendingPathComponent("journal").appendingPathComponent("insights")
        return try await client.perform(URLRequest(url: url), decode: AIJournalInsights.self)
    }
}

private struct AIChatServiceEnvironmentKey: EnvironmentKey {
    static let defaultValue: (any AIChatServicing)? = nil
}

extension EnvironmentValues {
    var aiChatService: (any AIChatServicing)? {
        get { self[AIChatServiceEnvironmentKey.self] }
        set { self[AIChatServiceEnvironmentKey.self] = newValue }
    }
}

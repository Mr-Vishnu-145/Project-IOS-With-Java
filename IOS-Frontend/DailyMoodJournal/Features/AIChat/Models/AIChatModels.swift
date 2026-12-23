import Foundation

enum AIServiceError: LocalizedError, Equatable {
    case invalidURL
    case validation(String)
    case unauthorized(String)
    case forbidden(String)
    case notFound(String)
    case conflict(String)
    case rateLimited(String)
    case serviceUnavailable(String)
    case offline(String)
    case timeout(String)
    case serverError(String)
    case decodingError(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid AI server configuration."
        case .validation(let message),
             .unauthorized(let message),
             .forbidden(let message),
             .notFound(let message),
             .conflict(let message),
             .rateLimited(let message),
             .serviceUnavailable(let message),
             .offline(let message),
             .timeout(let message),
             .serverError(let message):
            return message
        case .decodingError(let reason):
            return "Unable to understand the server response (\(reason))."
        }
    }
}

enum AIConversationStatus: String, CaseIterable, Codable, Equatable, Sendable {
    case active = "ACTIVE"
    case archived = "ARCHIVED"

    var displayName: String {
        switch self {
        case .active: return "Active"
        case .archived: return "Archived"
        }
    }
}

enum AIMessageRole: String, Codable, Equatable, Sendable {
    case user = "USER"
    case assistant = "ASSISTANT"
}

enum AIMessageStatus: String, Codable, Equatable, Sendable {
    case success = "SUCCESS"
    case failed = "FAILED"
}

struct AIChatRequest: Codable, Equatable, Sendable {
    let conversationId: UUID?
    let message: String

    enum CodingKeys: String, CodingKey {
        case conversationId
        case message
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        // Encode explicit `null` when starting a new conversation so backend contract stays explicit.
        try container.encode(conversationId, forKey: .conversationId)
        try container.encode(message, forKey: .message)
    }
}

struct AIChatResponse: Codable, Equatable, Sendable {
    let conversationId: UUID
    let messageId: UUID
    let answer: String
    let status: AIMessageStatus
    let createdAt: Date
}

struct AIConversation: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    var title: String
    var status: AIConversationStatus
    let createdAt: Date
    var updatedAt: Date
}

struct AIConversationUpdateRequest: Codable, Equatable, Sendable {
    let title: String?
    let status: AIConversationStatus?
}

struct AIMessage: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    let conversationId: UUID
    let role: AIMessageRole
    let content: String
    let status: AIMessageStatus
    let createdAt: Date
}

struct AIPageResponse<T: Codable & Equatable & Sendable>: Codable, Equatable, Sendable {
    let content: [T]
    let page: Int
    let size: Int
    let totalElements: Int
    let totalPages: Int
    let hasNext: Bool
    let hasPrevious: Bool
}

enum AIFeedbackRating: String, Codable, Equatable, Sendable {
    case helpful = "HELPFUL"
    case notHelpful = "NOT_HELPFUL"
}

struct AIFeedbackRequest: Codable, Equatable, Sendable {
    let conversationId: UUID?
    let messageId: UUID
    let rating: AIFeedbackRating
    let comment: String?
}

struct AIFeedbackResponse: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    let conversationId: UUID
    let messageId: UUID
    let rating: AIFeedbackRating
    let comment: String?
    let createdAt: Date
}

struct AIJournalAnalysis: Codable, Equatable, Sendable {
    let journalEntryId: String
    let mainThemes: [String]
    let possibleEmotions: [String]
    let challenges: [String]
    let achievements: [String]
    let suggestions: [String]
    let followUpQuestion: String
    let interpretationNotice: String
    let refreshed: Bool
    let updatedAt: Date
}

struct AIJournalInsights: Codable, Equatable, Sendable {
    struct ThemeFrequency: Identifiable, Codable, Equatable, Sendable {
        let label: String
        let count: Int

        var id: String { label }
    }

    let analyzedEntriesCount: Int
    let sufficientEvidence: Bool
    let evidenceNotice: String
    let topThemes: [ThemeFrequency]
    let topPossibleEmotions: [ThemeFrequency]
    let recentAnalyses: [AIJournalAnalysis]
}

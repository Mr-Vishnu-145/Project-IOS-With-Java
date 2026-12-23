import Foundation

enum AIMemoryType: String, CaseIterable, Codable, Identifiable, Equatable, Sendable {
    case goal = "GOAL"
    case habit = "HABIT"
    case preference = "PREFERENCE"
    case learning = "LEARNING"
    case personalContext = "PERSONAL_CONTEXT"
    case other = "OTHER"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .goal: return "Goal"
        case .habit: return "Habit"
        case .preference: return "Preference"
        case .learning: return "Learning"
        case .personalContext: return "Personal Context"
        case .other: return "Other"
        }
    }

    var systemImageName: String {
        switch self {
        case .goal: return "target"
        case .habit: return "repeat.circle.fill"
        case .preference: return "slider.horizontal.3"
        case .learning: return "book.fill"
        case .personalContext: return "person.text.rectangle.fill"
        case .other: return "tag.fill"
        }
    }
}

enum AIMemoryApprovalStatus: String, CaseIterable, Codable, Identifiable, Equatable, Sendable {
    case pending = "PENDING"
    case approved = "APPROVED"
    case rejected = "REJECTED"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .pending: return "Pending Review"
        case .approved: return "Approved"
        case .rejected: return "Rejected"
        }
    }
}

struct AIMemory: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    var memoryType: AIMemoryType
    var content: String
    let sourceType: String?
    let sourceId: String?
    var approvalStatus: AIMemoryApprovalStatus
    var active: Bool
    let createdAt: Date
    var updatedAt: Date
}

struct AIMemoryRequest: Codable, Equatable, Sendable {
    let memoryType: AIMemoryType
    let content: String
    let sourceType: String?
    let sourceId: String?
    let approvalStatus: AIMemoryApprovalStatus?
}

struct AIMemoryUpdateRequest: Codable, Equatable, Sendable {
    let memoryType: AIMemoryType?
    let content: String?
    let approvalStatus: AIMemoryApprovalStatus?
    let active: Bool?
}

import Foundation

/// Curated predefined reflection prompt (no AI generation claimed).
struct DailyPromptItem: Identifiable, Equatable, Sendable {
    let id: String
    let category: PromptCategory
    let question: String
}

enum PromptCatalog {
    static let allPrompts: [DailyPromptItem] = [
        DailyPromptItem(id: "g1", category: .gratitude, question: "What small, ordinary moment today quietly made your day brighter?"),
        DailyPromptItem(id: "g2", category: .gratitude, question: "Who or what supported you today, even in a subtle way?"),
        DailyPromptItem(id: "sg1", category: .selfGrowth, question: "What is one boundary or habit that protected your peace this week?"),
        DailyPromptItem(id: "sg2", category: .selfGrowth, question: "What challenge taught you something useful about how you respond under pressure?"),
        DailyPromptItem(id: "r1", category: .relationships, question: "Is there someone you appreciate and would like to send a kind message to?"),
        DailyPromptItem(id: "r2", category: .relationships, question: "How did a conversation today affect your energy or perspective?"),
        DailyPromptItem(id: "dw1", category: .dailyWins, question: "What is one thing you handled with patience or effort today?"),
        DailyPromptItem(id: "dw2", category: .dailyWins, question: "Which small task did you finish that your tomorrow self will thank you for?"),
        DailyPromptItem(id: "ea1", category: .emotionalAwareness, question: "If your current emotion could speak calmly, what would it ask for right now?"),
        DailyPromptItem(id: "ea2", category: .emotionalAwareness, question: "Where in your body are you noticing tension or ease at this moment?"),
        DailyPromptItem(id: "pr1", category: .personalReflection, question: "What mattered most to you today, and how did your time reflect it?"),
        DailyPromptItem(id: "pr2", category: .personalReflection, question: "What would make tonight feel restful and complete?")
    ]

    static func prompts(for category: PromptCategory?) -> [DailyPromptItem] {
        guard let category else { return allPrompts }
        return allPrompts.filter { $0.category == category }
    }

    /// Deterministic daily prompt for a given local calendar date.
    static func dailyPrompt(for date: Date = Date(), calendar: Calendar = .current) -> DailyPromptItem {
        let dayOfYear = calendar.ordinality(of: .day, in: .year, for: date) ?? 1
        return allPrompts[abs(dayOfYear) % allPrompts.count]
    }
}

/// Persisted reflection prompt answer matching backend `ReflectionResponseDto`.
struct ReflectionResponse: Identifiable, Codable, Equatable, Sendable {
    let id: String
    var promptCategory: PromptCategory
    var promptQuestion: String
    var responseText: String
    var mood: Mood?
    var moodEmoji: String?
    var reflectionDate: Date
    var linkedEntryId: String?
    var wordCount: Int
    let createdAt: Date
    var updatedAt: Date
}

struct ReflectionResponsePayload: Codable, Sendable {
    let promptCategory: PromptCategory
    let promptQuestion: String
    let responseText: String
    let mood: Mood?
    let reflectionDate: String
    let linkedEntryId: String?
}

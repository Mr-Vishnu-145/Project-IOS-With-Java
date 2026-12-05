import Foundation

/// Representation of a journal entry returned by the Java Spring Boot + PostgreSQL REST API.
struct JournalEntry: Identifiable, Codable, Equatable, Sendable {
    let id: String
    var title: String
    var notes: String
    var mood: Mood
    var moodEmoji: String?
    var category: JournalCategory
    var journalDate: Date
    let createdAt: Date
    var updatedAt: Date
    var status: EntryStatus
    var isPinned: Bool
    var isFavorite: Bool
    var promptCategory: PromptCategory?
    var promptQuestion: String?
    var tags: [String]

    init(
        id: String,
        title: String,
        notes: String,
        mood: Mood,
        moodEmoji: String? = nil,
        category: JournalCategory,
        journalDate: Date,
        createdAt: Date,
        updatedAt: Date,
        status: EntryStatus,
        isPinned: Bool,
        isFavorite: Bool = false,
        promptCategory: PromptCategory? = nil,
        promptQuestion: String? = nil,
        tags: [String] = []
    ) {
        self.id = id
        self.title = title
        self.notes = notes
        self.mood = mood
        self.moodEmoji = moodEmoji
        self.category = category
        self.journalDate = journalDate
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.status = status
        self.isPinned = isPinned
        self.isFavorite = isFavorite
        self.promptCategory = promptCategory
        self.promptQuestion = promptQuestion
        self.tags = tags
    }

    enum CodingKeys: String, CodingKey {
        case id, title, notes, mood, moodEmoji, category, journalDate, createdAt, updatedAt, status, isPinned
        case isFavorite, promptCategory, promptQuestion, tags
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        notes = try container.decode(String.self, forKey: .notes)
        mood = try container.decode(Mood.self, forKey: .mood)
        moodEmoji = try container.decodeIfPresent(String.self, forKey: .moodEmoji)
        category = try container.decode(JournalCategory.self, forKey: .category)
        journalDate = try container.decode(Date.self, forKey: .journalDate)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        updatedAt = try container.decode(Date.self, forKey: .updatedAt)
        status = try container.decode(EntryStatus.self, forKey: .status)
        isPinned = try container.decode(Bool.self, forKey: .isPinned)
        isFavorite = try container.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false
        promptCategory = try container.decodeIfPresent(PromptCategory.self, forKey: .promptCategory)
        promptQuestion = try container.decodeIfPresent(String.self, forKey: .promptQuestion)
        tags = try container.decodeIfPresent([String].self, forKey: .tags) ?? []
    }

    var notesPreview: String {
        let trimmed = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "No reflection notes yet." : trimmed
    }
}

/// JSON request body matching Spring Boot's `JournalEntryRequest`.
struct JournalEntryPayload: Codable, Sendable {
    let title: String
    let notes: String
    let mood: Mood
    let category: JournalCategory
    let journalDate: String
    let status: EntryStatus
    let isPinned: Bool
    let isFavorite: Bool?
    let promptCategory: PromptCategory?
    let promptQuestion: String?
    let tags: [String]?
}

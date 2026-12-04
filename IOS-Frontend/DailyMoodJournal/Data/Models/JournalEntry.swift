import Foundation

/// Immutable representation of a journal entry returned by the Java + MySQL REST API.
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
}

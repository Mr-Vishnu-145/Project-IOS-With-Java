import Foundation
import Observation

@MainActor
@Observable
final class JournalEditorViewModel {

    enum Mode {
        case create
        case edit(JournalEntry)

        var navigationTitle: String {
            switch self {
            case .create: return "New Journal Entry"
            case .edit: return "Edit Journal Entry"
            }
        }

        var submitButtonTitle: String {
            switch self {
            case .create: return "Save Entry"
            case .edit: return "Save Changes"
            }
        }
    }

    var title: String
    var category: JournalCategory
    var mood: Mood
    var journalDate: Date
    var notes: String
    var status: EntryStatus
    var isPinned: Bool
    var isFavorite: Bool
    var promptCategory: PromptCategory?
    var promptQuestion: String?
    var tags: [String]
    var customTagInput: String = ""

    private(set) var isSaving: Bool = false
    private(set) var validationErrorMessage: String?
    private(set) var saveErrorMessage: String?
    private(set) var successMessage: String?
    private(set) var didSaveSuccessfully: Bool = false

    let mode: Mode
    private let repository: any JournalRepository

    static let suggestedTags = [
        "Morning", "Evening", "Mindfulness", "Gratitude",
        "Self-Care", "Breakthrough", "Rest", "Connection"
    ]

    init(
        mode: Mode,
        repository: any JournalRepository,
        initialDate: Date = Date(),
        initialPromptCategory: PromptCategory? = nil,
        initialPromptQuestion: String? = nil,
        initialNotes: String? = nil
    ) {
        self.mode = mode
        self.repository = repository

        switch mode {
        case .create:
            self.title = ""
            self.category = .personal
            self.mood = .happy
            self.journalDate = initialDate
            self.notes = initialNotes ?? ""
            self.status = .published
            self.isPinned = false
            self.isFavorite = false
            self.promptCategory = initialPromptCategory
            self.promptQuestion = initialPromptQuestion
            self.tags = []
        case .edit(let entry):
            self.title = entry.title
            self.category = entry.category
            self.mood = entry.mood
            self.journalDate = entry.journalDate
            self.notes = entry.notes
            self.status = entry.status
            self.isPinned = entry.isPinned
            self.isFavorite = entry.isFavorite
            self.promptCategory = entry.promptCategory
            self.promptQuestion = entry.promptQuestion
            self.tags = entry.tags
        }
    }

    var titleCharacterCount: Int { title.count }
    var notesCharacterCount: Int { notes.count }
    var canSubmit: Bool { !isSaving && !didSaveSuccessfully }

    func toggleTag(_ tag: String) {
        if let idx = tags.firstIndex(of: tag) {
            tags.remove(at: idx)
        } else {
            tags.append(tag)
        }
    }

    func addCustomTag() {
        let cleaned = customTagInput
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
            .replacingOccurrences(of: ",", with: "")
        guard !cleaned.isEmpty else { return }
        if !tags.contains(cleaned) {
            tags.append(cleaned)
        }
        customTagInput = ""
    }

    func validate(for targetStatus: EntryStatus? = nil) throws {
        let effectiveStatus = targetStatus ?? status
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmedTitle.isEmpty { throw JournalValidationError.emptyTitle }
        if title.count > AppConfiguration.maxTitleLength {
            throw JournalValidationError.titleTooLong(maxLength: AppConfiguration.maxTitleLength)
        }
        if notes.count > AppConfiguration.maxNotesLength {
            throw JournalValidationError.notesTooLong(maxLength: AppConfiguration.maxNotesLength)
        }
        if effectiveStatus == .published && trimmedNotes.isEmpty {
            throw JournalValidationError.emptyNotesForPublished
        }
    }

    @discardableResult
    func save(overrideStatus: EntryStatus? = nil) async -> Bool {
        guard !isSaving, !didSaveSuccessfully else { return false }
        validationErrorMessage = nil
        saveErrorMessage = nil
        successMessage = nil

        let targetStatus = overrideStatus ?? status
        if let overrideStatus { status = overrideStatus }

        do {
            try validate(for: targetStatus)
        } catch {
            validationErrorMessage = error.localizedDescription
            return false
        }

        isSaving = true
        defer { isSaving = false }

        let cleanedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)

        do {
            switch mode {
            case .create:
                try await repository.createEntry(
                    title: cleanedTitle,
                    notes: cleanedNotes,
                    mood: mood,
                    category: category,
                    journalDate: journalDate,
                    status: targetStatus,
                    isPinned: isPinned,
                    isFavorite: isFavorite,
                    promptCategory: promptCategory,
                    promptQuestion: promptQuestion,
                    tags: tags
                )
            case .edit(let existing):
                try await repository.updateEntry(
                    id: existing.id,
                    title: cleanedTitle,
                    notes: cleanedNotes,
                    mood: mood,
                    category: category,
                    journalDate: journalDate,
                    status: targetStatus,
                    isPinned: isPinned,
                    isFavorite: isFavorite,
                    promptCategory: promptCategory,
                    promptQuestion: promptQuestion,
                    tags: tags
                )
            }
            didSaveSuccessfully = true
            successMessage = targetStatus == .draft ? "Draft saved." : "Journal entry saved."
            return true
        } catch {
            saveErrorMessage = error.localizedDescription
            return false
        }
    }

    func clearErrors() {
        validationErrorMessage = nil
        saveErrorMessage = nil
    }
}

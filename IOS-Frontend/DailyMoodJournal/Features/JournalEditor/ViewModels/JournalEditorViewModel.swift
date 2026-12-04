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

    private(set) var isSaving: Bool = false
    private(set) var validationErrorMessage: String?
    private(set) var saveErrorMessage: String?
    private(set) var successMessage: String?
    private(set) var didSaveSuccessfully: Bool = false

    let mode: Mode
    private let repository: any JournalRepository

    init(mode: Mode, repository: any JournalRepository) {
        self.mode = mode
        self.repository = repository

        switch mode {
        case .create:
            self.title = ""
            self.category = .personal
            self.mood = .happy
            self.journalDate = Date()
            self.notes = ""
            self.status = .published
            self.isPinned = false
        case .edit(let entry):
            self.title = entry.title
            self.category = entry.category
            self.mood = entry.mood
            self.journalDate = entry.journalDate
            self.notes = entry.notes
            self.status = entry.status
            self.isPinned = entry.isPinned
        }
    }

    var titleCharacterCount: Int { title.count }
    var notesCharacterCount: Int { notes.count }
    var canSubmit: Bool { !isSaving && !didSaveSuccessfully }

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
        guard !isSaving else { return false }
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
                    isPinned: isPinned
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
                    isPinned: isPinned
                )
            }
            didSaveSuccessfully = true
            successMessage = targetStatus == .draft ? "Draft saved to MySQL." : "Journal entry saved to MySQL."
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

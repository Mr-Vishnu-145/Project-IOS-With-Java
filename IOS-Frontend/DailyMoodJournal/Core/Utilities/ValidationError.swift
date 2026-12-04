import Foundation

/// Validation and domain errors surfaced by ViewModels and Repositories.
enum JournalValidationError: LocalizedError, Equatable {
    case emptyTitle
    case titleTooLong(maxLength: Int)
    case emptyNotesForPublished
    case notesTooLong(maxLength: Int)
    case invalidDateRange

    var errorDescription: String? {
        switch self {
        case .emptyTitle:
            return "Please enter a title for your journal entry."
        case .titleTooLong(let maxLength):
            return "Title must be \(maxLength) characters or fewer."
        case .emptyNotesForPublished:
            return "Please write some reflection notes before publishing, or save this entry as a Draft."
        case .notesTooLong(let maxLength):
            return "Notes must be \(maxLength) characters or fewer."
        case .invalidDateRange:
            return "The start date cannot be later than the end date."
        }
    }
}

/// Persistence layer errors mapped to user-friendly messages.
enum PersistenceError: LocalizedError {
    case saveFailed(String)
    case fetchFailed(String)
    case deleteFailed(String)
    case entryNotFound

    var errorDescription: String? {
        switch self {
        case .saveFailed(let reason):
            return "Could not save your journal entry. \(reason)"
        case .fetchFailed(let reason):
            return "Could not load your journal entries. \(reason)"
        case .deleteFailed(let reason):
            return "Could not delete the journal entry. \(reason)"
        case .entryNotFound:
            return "The selected journal entry could not be found."
        }
    }
}

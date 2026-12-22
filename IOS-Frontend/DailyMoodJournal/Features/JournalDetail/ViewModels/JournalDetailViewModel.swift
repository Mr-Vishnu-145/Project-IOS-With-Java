import Foundation
import Observation

@MainActor
@Observable
final class JournalDetailViewModel {

    private(set) var entry: JournalEntry
    private(set) var errorMessage: String?
    private(set) var didDelete: Bool = false
    private(set) var isEntryMissing: Bool = false
    private(set) var isMutating: Bool = false

    private let repository: any JournalRepository
    private var changeToken: NotificationToken?

    init(
        entry: JournalEntry,
        repository: any JournalRepository,
        notificationCenter: NotificationCenter = .default
    ) {
        self.entry = entry
        self.repository = repository
        self.changeToken = NotificationToken(
            notificationCenter: notificationCenter,
            name: AppConfiguration.journalDataDidChangeNotification
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.reload()
            }
        }
    }

    func reload() async {
        guard !didDelete else { return }
        do {
            entry = try await repository.fetchEntry(id: entry.id)
            isEntryMissing = false
        } catch {
            isEntryMissing = true
            errorMessage = error.localizedDescription
        }
    }

    func togglePin() async {
        guard !isMutating, !didDelete else { return }
        isMutating = true
        defer { isMutating = false }
        errorMessage = nil
        do {
            entry = try await repository.setPinned(!entry.isPinned, for: entry.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func toggleFavorite() async {
        guard !isMutating, !didDelete else { return }
        isMutating = true
        defer { isMutating = false }
        errorMessage = nil
        do {
            entry = try await repository.setFavorite(!entry.isFavorite, for: entry.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func toggleStatus() async {
        guard !isMutating, !didDelete else { return }
        isMutating = true
        defer { isMutating = false }
        errorMessage = nil
        let nextStatus: EntryStatus = entry.status == .draft ? .published : .draft
        do {
            entry = try await repository.updateStatus(nextStatus, for: entry.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func deleteEntry() async -> Bool {
        guard !isMutating, !didDelete else { return false }
        isMutating = true
        defer { isMutating = false }
        errorMessage = nil
        do {
            try await repository.deleteEntry(id: entry.id)
            didDelete = true
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}

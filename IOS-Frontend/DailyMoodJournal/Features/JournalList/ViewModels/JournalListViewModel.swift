import Foundation
import Observation

@MainActor
@Observable
final class JournalListViewModel {

    private(set) var entries: [JournalEntry] = []
    private(set) var errorMessage: String?
    private(set) var mutatingEntryIDs: Set<String> = []

    var sortOption: JournalSortOption = .newestFirst

    private let repository: any JournalRepository
    private var changeToken: NotificationToken?

    init(
        repository: any JournalRepository,
        notificationCenter: NotificationCenter = .default
    ) {
        self.repository = repository
        self.changeToken = NotificationToken(
            notificationCenter: notificationCenter,
            name: AppConfiguration.journalDataDidChangeNotification
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.loadEntries()
            }
        }
    }

    var pinnedEntries: [JournalEntry] { entries.filter(\.isPinned) }
    var unpinnedEntries: [JournalEntry] { entries.filter { !$0.isPinned } }

    func loadEntries() async {
        errorMessage = nil
        do {
            entries = try await repository.fetchEntries(filter: JournalFilter(), sortBy: sortOption)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func togglePin(for entry: JournalEntry) async {
        guard !mutatingEntryIDs.contains(entry.id) else { return }
        mutatingEntryIDs.insert(entry.id)
        defer { mutatingEntryIDs.remove(entry.id) }
        do {
            try await repository.setPinned(!entry.isPinned, for: entry.id)
            await loadEntries()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func deleteEntry(_ entry: JournalEntry) async {
        guard !mutatingEntryIDs.contains(entry.id) else { return }
        mutatingEntryIDs.insert(entry.id)
        defer { mutatingEntryIDs.remove(entry.id) }
        do {
            try await repository.deleteEntry(id: entry.id)
            await loadEntries()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

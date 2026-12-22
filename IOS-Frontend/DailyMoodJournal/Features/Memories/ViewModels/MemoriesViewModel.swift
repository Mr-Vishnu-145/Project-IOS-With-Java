import Foundation
import Observation

@MainActor
@Observable
final class MemoriesViewModel {

    enum FilterScope: String, CaseIterable, Identifiable {
        case all = "Timeline"
        case onThisDay = "On This Day"
        case favorites = "Favorites"

        var id: String { rawValue }
    }

    var selectedScope: FilterScope = .all
    var memoryRemindersEnabled: Bool {
        didSet {
            userDefaults.set(memoryRemindersEnabled, forKey: AppConfiguration.StorageKeys.memoryRemindersEnabled)
        }
    }

    private(set) var collection: MemoriesCollection = .empty
    private(set) var isLoading: Bool = false
    private(set) var errorMessage: String?
    private(set) var mutatingEntryIDs: Set<String> = []

    private let repository: any JournalRepository
    private let userDefaults: UserDefaults
    private var changeToken: NotificationToken?

    init(
        repository: any JournalRepository,
        userDefaults: UserDefaults = .standard,
        notificationCenter: NotificationCenter = .default
    ) {
        self.repository = repository
        self.userDefaults = userDefaults
        if userDefaults.object(forKey: AppConfiguration.StorageKeys.memoryRemindersEnabled) == nil {
            self.memoryRemindersEnabled = true
        } else {
            self.memoryRemindersEnabled = userDefaults.bool(forKey: AppConfiguration.StorageKeys.memoryRemindersEnabled)
        }

        self.changeToken = NotificationToken(
            notificationCenter: notificationCenter,
            name: AppConfiguration.journalDataDidChangeNotification
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.loadMemories()
            }
        }
    }

    var displayedEntries: [JournalEntry] {
        switch selectedScope {
        case .all:
            return collection.previousMonths
        case .onThisDay:
            return collection.onThisDay
        case .favorites:
            return collection.favorites
        }
    }

    func loadMemories(referenceDate: Date = Date()) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            collection = try await repository.fetchMemories(referenceDate: referenceDate)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func toggleFavorite(for entry: JournalEntry) async {
        guard !mutatingEntryIDs.contains(entry.id) else { return }
        mutatingEntryIDs.insert(entry.id)
        defer { mutatingEntryIDs.remove(entry.id) }
        errorMessage = nil
        do {
            _ = try await repository.setFavorite(!entry.isFavorite, for: entry.id)
            await loadMemories()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

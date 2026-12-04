import Foundation
import Observation

@MainActor
@Observable
final class SearchFilterViewModel {

    var filter = JournalFilter()
    var sortOption: JournalSortOption = .newestFirst

    private(set) var results: [JournalEntry] = []
    private(set) var errorMessage: String?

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
                await self?.applySearchAndFilters()
            }
        }
    }

    var hasActiveFilters: Bool { filter.hasActiveFilters }
    var activeFacetCount: Int { filter.activeFacetCount }

    func applySearchAndFilters() async {
        errorMessage = nil

        if filter.useDateRange,
           let start = filter.startDate,
           let end = filter.endDate,
           start.startOfDay() > end.endOfDay() {
            errorMessage = JournalValidationError.invalidDateRange.localizedDescription
            results = []
            return
        }

        do {
            results = try await repository.fetchEntries(filter: filter, sortBy: sortOption)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func clearAllFilters() async {
        filter.clearAll()
        await applySearchAndFilters()
    }
}

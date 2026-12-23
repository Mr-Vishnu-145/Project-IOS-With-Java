import Foundation
import Observation

@MainActor
@Observable
final class DashboardViewModel {

    private(set) var statistics: DashboardStatistics = .empty
    private(set) var isLoading: Bool = false
    private(set) var errorMessage: String?

    private(set) var aiInsights: AIJournalInsights?
    private(set) var isLoadingAIInsights: Bool = false
    private(set) var aiInsightsError: String?

    private let repository: any JournalRepository
    private let aiService: (any AIChatServicing)?
    private let calendar: Calendar
    private var changeToken: NotificationToken?

    init(
        repository: any JournalRepository,
        aiService: (any AIChatServicing)? = nil,
        calendar: Calendar = .current,
        notificationCenter: NotificationCenter = .default
    ) {
        self.repository = repository
        self.aiService = aiService
        self.calendar = calendar
        self.changeToken = NotificationToken(
            notificationCenter: notificationCenter,
            name: AppConfiguration.journalDataDidChangeNotification
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.loadDashboard()
            }
        }
    }

    func greeting(for date: Date = Date()) -> String {
        date.timeOfDayGreeting(calendar: calendar)
    }

    func formattedDate(for date: Date = Date()) -> String {
        date.formattedFullDate
    }

    func loadDashboard(referenceDate: Date = Date()) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            statistics = try await repository.fetchDashboardStatistics(referenceDate: referenceDate)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func loadAIInsights(using serviceOverride: (any AIChatServicing)? = nil) async {
        let activeService = serviceOverride ?? aiService
        guard let activeService else { return }
        guard !isLoadingAIInsights else { return }

        isLoadingAIInsights = true
        aiInsightsError = nil
        defer { isLoadingAIInsights = false }

        do {
            aiInsights = try await activeService.fetchJournalInsights()
        } catch is CancellationError {
            // Ignore task cancellation
        } catch {
            aiInsightsError = error.localizedDescription
        }
    }
}

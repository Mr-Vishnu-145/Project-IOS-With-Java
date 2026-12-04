import Foundation
import Observation

@MainActor
@Observable
final class SettingsViewModel {

    private(set) var statistics: DashboardStatistics = .empty
    private(set) var statusMessage: String?
    private(set) var errorMessage: String?

    private let repository: any JournalRepository
    let appLockManager: AppLockManager
    private var changeToken: NotificationToken?

    init(
        repository: any JournalRepository,
        appLockManager: AppLockManager,
        notificationCenter: NotificationCenter = .default
    ) {
        self.repository = repository
        self.appLockManager = appLockManager
        self.changeToken = NotificationToken(
            notificationCenter: notificationCenter,
            name: AppConfiguration.journalDataDidChangeNotification
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.loadSummary()
            }
        }
    }

    var appVersionString: String {
        let shortVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let buildNumber = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "Version \(shortVersion) (\(buildNumber))"
    }

    func loadSummary() async {
        errorMessage = nil
        do {
            statistics = try await repository.fetchDashboardStatistics(referenceDate: Date())
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func clearAllJournalData() async {
        errorMessage = nil
        statusMessage = nil
        do {
            try await repository.deleteAllEntries()
            await loadSummary()
            statusMessage = "All journal entries have been permanently deleted."
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func saveAppPIN(_ pin: String) throws {
        errorMessage = nil
        try appLockManager.saveAppPIN(pin)
        statusMessage = "App PIN saved securely in Keychain."
    }

    func removeAppPIN() {
        errorMessage = nil
        do {
            try appLockManager.removeAppPIN()
            statusMessage = "App PIN removed from Keychain."
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func clearTransientMessages() {
        statusMessage = nil
        errorMessage = nil
    }
}

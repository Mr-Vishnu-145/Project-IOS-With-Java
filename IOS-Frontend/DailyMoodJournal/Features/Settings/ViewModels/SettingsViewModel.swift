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
    let authSessionManager: AuthSessionManager?
    private var changeToken: NotificationToken?

    init(
        repository: any JournalRepository,
        appLockManager: AppLockManager,
        authSessionManager: AuthSessionManager? = nil,
        notificationCenter: NotificationCenter = .default
    ) {
        self.repository = repository
        self.appLockManager = appLockManager
        self.authSessionManager = authSessionManager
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

    func toggleFaceIDSessionUnlock(_ enabled: Bool) async {
        guard let authSessionManager else { return }
        errorMessage = nil
        statusMessage = nil
        do {
            if enabled {
                try await authSessionManager.enableFaceIDSessionUnlock()
                statusMessage = "\(authSessionManager.biometricAvailability.displayName) session unlock enabled."
            } else {
                try authSessionManager.disableFaceIDSessionUnlock()
                statusMessage = "\(authSessionManager.biometricAvailability.displayName) session unlock disabled."
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func lockJournalNow() {
        if let authSessionManager, authSessionManager.isBiometricSessionEnabled {
            authSessionManager.lockCurrentSessionForBiometricEntry()
            return
        }
        if appLockManager.isAppLockEnabled {
            appLockManager.lockApp()
        } else {
            errorMessage = "Enable App Lock or Face ID Session Unlock first."
        }
    }

    func signOut() async {
        await authSessionManager?.logout()
    }

    func clearTransientMessages() {
        statusMessage = nil
        errorMessage = nil
    }
}

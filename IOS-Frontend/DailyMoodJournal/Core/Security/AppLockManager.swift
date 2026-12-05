import Foundation
import Observation

/// Coordinates app-wide local lock state, launch splash transition, and Settings security preferences.
///
/// Authentication concerns are intentionally kept isolated from journal business logic and SwiftData.
@MainActor
@Observable
final class AppLockManager {

    // MARK: - Published State

    private(set) var isShowingLaunchSplash: Bool = true
    private(set) var isLocked: Bool = false
    private(set) var isAuthenticating: Bool = false
    private(set) var statusMessage: String?
    private(set) var showManualFallbackOption: Bool = false
    private(set) var hasAppPIN: Bool = false

    var isAppLockEnabled: Bool {
        didSet {
            userDefaults.set(isAppLockEnabled, forKey: AppConfiguration.StorageKeys.appLockEnabled)
            if !isAppLockEnabled {
                isLocked = false
                statusMessage = nil
                showManualFallbackOption = false
            }
        }
    }

    var isBiometricUnlockEnabled: Bool {
        didSet {
            userDefaults.set(isBiometricUnlockEnabled, forKey: AppConfiguration.StorageKeys.biometricUnlockEnabled)
        }
    }

    var lockBehavior: AppLockBehavior {
        didSet {
            userDefaults.set(lockBehavior.rawValue, forKey: AppConfiguration.StorageKeys.lockBehavior)
        }
    }

    // MARK: - Dependencies

    private let biometricService: any BiometricAuthenticating
    private let credentialStore: any SecureCredentialStore
    private let userDefaults: UserDefaults

    // MARK: - Init

    init(
        biometricService: any BiometricAuthenticating = BiometricService(),
        credentialStore: any SecureCredentialStore = KeychainService(),
        userDefaults: UserDefaults = .standard
    ) {
        self.biometricService = biometricService
        self.credentialStore = credentialStore
        self.userDefaults = userDefaults
        self.hasAppPIN = credentialStore.hasAppPIN()

        self.isAppLockEnabled = userDefaults.bool(forKey: AppConfiguration.StorageKeys.appLockEnabled)
        if userDefaults.object(forKey: AppConfiguration.StorageKeys.biometricUnlockEnabled) == nil {
            self.isBiometricUnlockEnabled = true
        } else {
            self.isBiometricUnlockEnabled = userDefaults.bool(forKey: AppConfiguration.StorageKeys.biometricUnlockEnabled)
        }

        if let rawBehavior = userDefaults.string(forKey: AppConfiguration.StorageKeys.lockBehavior),
           let parsed = AppLockBehavior(rawValue: rawBehavior) {
            self.lockBehavior = parsed
        } else {
            self.lockBehavior = .immediate
        }

        if self.isAppLockEnabled {
            self.isLocked = true
        }
    }

    // MARK: - Capabilities

    var biometricAvailability: BiometricAvailability {
        biometricService.checkAvailability()
    }

    var canUseDevicePasscode: Bool {
        biometricService.canEvaluateDevicePasscode()
    }

    var canEnableAppLock: Bool {
        biometricAvailability.isAvailable || canUseDevicePasscode || hasAppPIN
    }

    // MARK: - Lifecycle

    func completeLaunchSplash(autoPromptBiometrics: Bool = true) async {
        try? await Task.sleep(for: .milliseconds(650))
        isShowingLaunchSplash = false

        if autoPromptBiometrics && isAppLockEnabled && isLocked && isBiometricUnlockEnabled && biometricAvailability.isAvailable {
            await unlockWithBiometrics()
        }
    }

    /// Testing helper to skip splash delay deterministically.
    func finishLaunchImmediately() {
        isShowingLaunchSplash = false
    }

    func handleSceneDidEnterBackground(at date: Date = Date()) {
        guard isAppLockEnabled else { return }
        userDefaults.set(date.timeIntervalSince1970, forKey: AppConfiguration.StorageKeys.lastBackgroundTimestamp)

        if lockBehavior == .immediate {
            lockApp()
        }
    }

    func handleSceneDidBecomeActive(at date: Date = Date()) {
        guard isAppLockEnabled else { return }
        guard let graceSeconds = lockBehavior.gracePeriodSeconds else {
            // `.onLaunchOnly` does not re-lock when returning from background.
            return
        }

        let lastTimestamp = userDefaults.double(forKey: AppConfiguration.StorageKeys.lastBackgroundTimestamp)
        if lastTimestamp > 0 {
            let elapsed = date.timeIntervalSince1970 - lastTimestamp
            if elapsed >= graceSeconds {
                lockApp()
            }
        }
    }

    func lockApp() {
        guard isAppLockEnabled else { return }
        isLocked = true
        statusMessage = nil
        showManualFallbackOption = !isBiometricUnlockEnabled || !biometricAvailability.isAvailable
    }

    // MARK: - Authentication Actions

    func unlockWithBiometrics() async {
        guard !isAuthenticating else { return }
        isAuthenticating = true
        statusMessage = nil
        defer { isAuthenticating = false }

        let reason = "Unlock your private Daily Mood Journal entries."
        let result = await biometricService.authenticateWithBiometrics(reason: reason)
        handleAuthResult(result)
    }

    func unlockWithDevicePasscode() async {
        guard !isAuthenticating else { return }
        isAuthenticating = true
        statusMessage = nil
        defer { isAuthenticating = false }

        let reason = "Enter your device passcode to unlock Daily Mood Journal."
        let result = await biometricService.authenticateWithDevicePasscode(reason: reason)
        handleAuthResult(result)
    }

    @discardableResult
    func unlockWithAppPIN(_ pin: String) -> Bool {
        guard hasAppPIN else {
            statusMessage = "No App PIN is configured."
            return false
        }
        if credentialStore.verifyAppPIN(pin) {
            isLocked = false
            statusMessage = nil
            showManualFallbackOption = false
            return true
        } else {
            statusMessage = "Incorrect App PIN. Please try again."
            return false
        }
    }

    // MARK: - App PIN Management

    func saveAppPIN(_ pin: String) throws {
        try credentialStore.saveAppPIN(pin)
        hasAppPIN = credentialStore.hasAppPIN()
    }

    func removeAppPIN() throws {
        try credentialStore.clearAppPIN()
        hasAppPIN = credentialStore.hasAppPIN()
    }

    // MARK: - Private Mapping

    private func handleAuthResult(_ result: BiometricAuthResult) {
        switch result {
        case .authenticated:
            isLocked = false
            statusMessage = nil
            showManualFallbackOption = false
        case .cancelled:
            statusMessage = "Authentication was cancelled. Tap below to try again."
            showManualFallbackOption = true
        case .fallbackRequested:
            statusMessage = "Choose your App PIN or Device Passcode to unlock."
            showManualFallbackOption = true
        case .lockout:
            statusMessage = "Biometrics are temporarily locked. Please unlock with your passcode or App PIN."
            showManualFallbackOption = true
        case .unavailable(let reason):
            statusMessage = reason
            showManualFallbackOption = true
        case .failed(let message):
            statusMessage = message
            showManualFallbackOption = true
        }
    }
}

import Foundation
import Observation

/// ViewModel managing user input on the App Lock screen (App PIN entry and unlock triggers).
@MainActor
@Observable
final class AppLockViewModel {

    var pinInput: String = ""
    var showPINEntry: Bool = false

    private let appLockManager: AppLockManager
    let onSignOut: (() -> Void)?

    init(appLockManager: AppLockManager, onSignOut: (() -> Void)? = nil) {
        self.appLockManager = appLockManager
        self.onSignOut = onSignOut
    }

    var biometricAvailability: BiometricAvailability {
        appLockManager.biometricAvailability
    }

    var isBiometricButtonVisible: Bool {
        appLockManager.isBiometricUnlockEnabled && biometricAvailability.isAvailable
    }

    var canUseDevicePasscode: Bool {
        appLockManager.canUseDevicePasscode
    }

    var hasAppPIN: Bool {
        appLockManager.hasAppPIN
    }

    var isAuthenticating: Bool {
        appLockManager.isAuthenticating
    }

    var statusMessage: String? {
        appLockManager.statusMessage
    }

    var showManualFallbackOption: Bool {
        appLockManager.showManualFallbackOption
    }

    var isPINLockedOut: Bool {
        appLockManager.isPINLockedOut()
    }

    var remainingPINLockoutSeconds: Int {
        appLockManager.remainingPINLockoutSeconds()
    }

    func attemptBiometricUnlock() async {
        await appLockManager.unlockWithBiometrics()
    }

    func attemptDevicePasscodeUnlock() async {
        await appLockManager.unlockWithDevicePasscode()
    }

    func submitAppPIN() {
        let unlocked = appLockManager.unlockWithAppPIN(pinInput)
        if unlocked {
            pinInput = ""
            showPINEntry = false
        } else {
            pinInput = ""
        }
    }
}

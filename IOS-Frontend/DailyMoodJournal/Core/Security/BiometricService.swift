import Foundation
import LocalAuthentication

/// Hardware biometric capability reported by `LAContext`.
enum BiometricAvailability: Equatable, Sendable {
    case faceID
    case touchID
    case opticID
    case unavailable(reason: String)

    var isAvailable: Bool {
        switch self {
        case .faceID, .touchID, .opticID:
            return true
        case .unavailable:
            return false
        }
    }

    var displayName: String {
        switch self {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .opticID: return "Optic ID"
        case .unavailable: return "Biometrics Unavailable"
        }
    }

    var systemImageName: String {
        switch self {
        case .faceID: return "faceid"
        case .touchID: return "touchid"
        case .opticID: return "opticid"
        case .unavailable: return "lock.shield"
        }
    }
}

/// Outcome returned by an authentication attempt so the UI can react cleanly
/// to success, user cancellation, fallback requests, lockout, or hardware issues.
enum BiometricAuthResult: Equatable, Sendable {
    case authenticated
    case cancelled
    case fallbackRequested
    case lockout
    case unavailable(String)
    case failed(String)
}

/// Protocol abstracting `LocalAuthentication` so authentication flows can be
/// unit tested deterministically without requiring physical biometric hardware.
protocol BiometricAuthenticating: Sendable {
    func checkAvailability() -> BiometricAvailability
    func canEvaluateDevicePasscode() -> Bool
    func authenticateWithBiometrics(reason: String) async -> BiometricAuthResult
    func authenticateWithDevicePasscode(reason: String) async -> BiometricAuthResult
    func authenticateForKeychainAccess(reason: String) async -> (BiometricAuthResult, LAContext?)
}

/// Production `LocalAuthentication` wrapper.
///
/// Note: `LocalAuthentication` never exposes or stores biometric templates;
/// all biometric matching happens inside the Secure Enclave managed by iOS.
final class BiometricService: BiometricAuthenticating, @unchecked Sendable {

    func checkAvailability() -> BiometricAvailability {
        let context = LAContext()
        var error: NSError?
        let canEvaluate = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)

        if canEvaluate {
            switch context.biometryType {
            case .faceID:
                return .faceID
            case .touchID:
                return .touchID
            case .opticID:
                return .opticID
            case .none:
                return .unavailable(reason: "Biometric hardware is not available on this device.")
            @unknown default:
                return .unavailable(reason: "Biometric hardware is not supported.")
            }
        }

        if let laError = error as? LAError {
            return .unavailable(reason: Self.userMessage(for: laError))
        }
        return .unavailable(reason: error?.localizedDescription ?? "Biometric authentication is unavailable.")
    }

    func canEvaluateDevicePasscode() -> Bool {
        let context = LAContext()
        var error: NSError?
        return context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
    }

    func authenticateWithBiometrics(reason: String) async -> BiometricAuthResult {
        let (result, _) = await evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, reason: reason)
        return result
    }

    func authenticateWithDevicePasscode(reason: String) async -> BiometricAuthResult {
        let (result, _) = await evaluatePolicy(.deviceOwnerAuthentication, reason: reason)
        return result
    }

    func authenticateForKeychainAccess(reason: String) async -> (BiometricAuthResult, LAContext?) {
        await evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, reason: reason)
    }

    private func evaluatePolicy(_ policy: LAPolicy, reason: String) async -> (BiometricAuthResult, LAContext?) {
        let context = LAContext()
        context.localizedFallbackTitle = "Use Password"

        var precheckError: NSError?
        guard context.canEvaluatePolicy(policy, error: &precheckError) else {
            if let laError = precheckError as? LAError {
                return (Self.mapError(laError), nil)
            }
            return (.unavailable(precheckError?.localizedDescription ?? "Authentication is unavailable on this device."), nil)
        }

        return await withCheckedContinuation { continuation in
            context.evaluatePolicy(policy, localizedReason: reason) { success, error in
                if success {
                    continuation.resume(returning: (.authenticated, context))
                    return
                }
                if let laError = error as? LAError {
                    continuation.resume(returning: (Self.mapError(laError), nil))
                    return
                }
                continuation.resume(returning: (.failed(error?.localizedDescription ?? "Authentication failed. Please try again."), nil))
            }
        }
    }

    static func mapError(_ error: LAError) -> BiometricAuthResult {
        switch error.code {
        case .userCancel, .systemCancel, .appCancel:
            return .cancelled
        case .userFallback:
            return .fallbackRequested
        case .biometryLockout:
            return .lockout
        case .biometryNotAvailable, .biometryNotEnrolled, .passcodeNotSet:
            return .unavailable(userMessage(for: error))
        case .authenticationFailed:
            return .failed("Authentication was not recognized. Please try again.")
        default:
            return .failed(error.localizedDescription)
        }
    }

    static func userMessage(for error: LAError) -> String {
        switch error.code {
        case .biometryNotAvailable:
            return "Face ID or Touch ID is not available on this device."
        case .biometryNotEnrolled:
            return "No Face ID or Touch ID is enrolled in iOS Settings."
        case .biometryLockout:
            return "Biometrics are temporarily locked after too many failed attempts. Please sign in with your password."
        case .passcodeNotSet:
            return "Set a device passcode in iOS Settings or configure an App PIN to lock your journal."
        default:
            return error.localizedDescription
        }
    }
}

import CryptoKit
import Foundation
import LocalAuthentication
import Security

/// Abstraction for secure local credential storage (App PIN + authenticated session credentials).
protocol SecureCredentialStore: Sendable {
    func hasAppPIN() -> Bool
    func saveAppPIN(_ pin: String) throws
    func verifyAppPIN(_ pin: String) -> Bool
    func clearAppPIN() throws
}

protocol AuthSessionStoring: Sendable {
    func saveSessionTokens(accessToken: String, refreshToken: String?, user: AuthUserProfile) throws
    func readAccessToken() -> String?
    func readRefreshToken() -> String?
    func readCachedUserProfile() -> AuthUserProfile?
    func saveBiometricProtectedRefreshToken(_ refreshToken: String) throws
    func readBiometricProtectedRefreshToken(using context: LAContext?) throws -> String?
    func hasBiometricProtectedCredential() -> Bool
    func clearBiometricProtectedCredential() throws
    func clearAllSessionCredentials() throws
}

enum KeychainError: LocalizedError, Equatable {
    case invalidPINFormat
    case unexpectedStatus(OSStatus)
    case encodingError
    case accessControlCreationFailed
    case biometricCredentialInvalidated

    var errorDescription: String? {
        switch self {
        case .invalidPINFormat:
            return "PIN must be \(AppConfiguration.minPINLength) to \(AppConfiguration.maxPINLength) digits."
        case .unexpectedStatus(let status):
            return "Keychain operation failed (status \(status))."
        case .encodingError:
            return "Could not encode security credential."
        case .accessControlCreationFailed:
            return "Could not configure biometric Keychain access control on this device."
        case .biometricCredentialInvalidated:
            return "Biometric enrollment changed or the credential expired. Please sign in with your password."
        }
    }
}

/// Keychain-backed credential store for App PINs, JWT tokens, and biometric-protected refresh credentials.
///
/// Security model:
/// - Access tokens, refresh tokens, and user profiles are saved with `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`
///   and never written to `UserDefaults`.
/// - When Face ID session unlock is enabled, the unlock refresh credential is stored separately with
///   `SecAccessControlCreateWithFlags(..., .biometryCurrentSet)` so changes to Face ID enrollment automatically
///   invalidate the stored biometric token and require password re-authentication.
final class KeychainService: SecureCredentialStore, AuthSessionStoring, @unchecked Sendable {

    private let service: String
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(service: String = AppConfiguration.Keychain.service) {
        self.service = service
    }

    // MARK: - App PIN

    func hasAppPIN() -> Bool {
        (try? readData(account: AppConfiguration.Keychain.pinHashAccount)) != nil &&
        (try? readData(account: AppConfiguration.Keychain.pinSaltAccount)) != nil
    }

    func saveAppPIN(_ pin: String) throws {
        guard Self.isValidPINFormat(pin) else {
            throw KeychainError.invalidPINFormat
        }

        let salt = try generateRandomSalt(byteCount: 16)
        let hash = hashPIN(pin, salt: salt)

        try storeData(salt, account: AppConfiguration.Keychain.pinSaltAccount)
        try storeData(hash, account: AppConfiguration.Keychain.pinHashAccount)
    }

    func verifyAppPIN(_ pin: String) -> Bool {
        guard
            let salt = try? readData(account: AppConfiguration.Keychain.pinSaltAccount),
            let storedHash = try? readData(account: AppConfiguration.Keychain.pinHashAccount)
        else {
            return false
        }

        let candidateHash = hashPIN(pin, salt: salt)
        return constantTimeEquals(candidateHash, storedHash)
    }

    func clearAppPIN() throws {
        try deleteData(account: AppConfiguration.Keychain.pinHashAccount)
        try deleteData(account: AppConfiguration.Keychain.pinSaltAccount)
    }

    static func isValidPINFormat(_ pin: String) -> Bool {
        let count = pin.count
        guard count >= AppConfiguration.minPINLength && count <= AppConfiguration.maxPINLength else {
            return false
        }
        return pin.allSatisfy { $0.isNumber && $0.isASCII }
    }

    // MARK: - Session Credentials & Biometric Access Control

    func saveSessionTokens(accessToken: String, refreshToken: String?, user: AuthUserProfile) throws {
        guard let accessData = accessToken.data(using: .utf8) else {
            throw KeychainError.encodingError
        }
        try storeData(accessData, account: AppConfiguration.Keychain.accessTokenAccount)

        if let refreshToken, let refreshData = refreshToken.data(using: .utf8) {
            try storeData(refreshData, account: AppConfiguration.Keychain.refreshTokenAccount)
        } else {
            try deleteData(account: AppConfiguration.Keychain.refreshTokenAccount)
        }

        let profileData = try encoder.encode(user)
        try storeData(profileData, account: AppConfiguration.Keychain.userProfileAccount)
    }

    func readAccessToken() -> String? {
        guard let data = try? readData(account: AppConfiguration.Keychain.accessTokenAccount) else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    func readRefreshToken() -> String? {
        guard let data = try? readData(account: AppConfiguration.Keychain.refreshTokenAccount) else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    func readCachedUserProfile() -> AuthUserProfile? {
        guard let data = try? readData(account: AppConfiguration.Keychain.userProfileAccount) else {
            return nil
        }
        return try? decoder.decode(AuthUserProfile.self, from: data)
    }

    func saveBiometricProtectedRefreshToken(_ refreshToken: String) throws {
        guard let tokenData = refreshToken.data(using: .utf8) else {
            throw KeychainError.encodingError
        }

        var error: Unmanaged<CFError>?
        guard let accessControl = SecAccessControlCreateWithFlags(
            kCFAllocatorDefault,
            kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            .biometryCurrentSet,
            &error
        ) else {
            throw KeychainError.accessControlCreationFailed
        }

        let account = AppConfiguration.Keychain.biometricRefreshTokenAccount
        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(baseQuery as CFDictionary)

        var attributes = baseQuery
        attributes[kSecValueData as String] = tokenData
        attributes[kSecAttrAccessControl as String] = accessControl

        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw KeychainError.unexpectedStatus(status)
        }
    }

    func readBiometricProtectedRefreshToken(using context: LAContext?) throws -> String? {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: AppConfiguration.Keychain.biometricRefreshTokenAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        if let context {
            query[kSecUseAuthenticationContext as String] = context
        }

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        if status == errSecItemNotFound {
            throw KeychainError.biometricCredentialInvalidated
        }
        if status == errSecAuthFailed || status == errSecUserCanceled {
            throw KeychainError.biometricCredentialInvalidated
        }
        guard status == errSecSuccess else {
            throw KeychainError.unexpectedStatus(status)
        }
        guard let data = result as? Data, let token = String(data: data, encoding: .utf8) else {
            throw KeychainError.encodingError
        }
        return token
    }

    func hasBiometricProtectedCredential() -> Bool {
        let context = LAContext()
        context.interactionNotAllowed = true
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: AppConfiguration.Keychain.biometricRefreshTokenAccount,
            kSecMatchLimit as String: kSecMatchLimitOne,
            kSecUseAuthenticationContext as String: context
        ]
        let status = SecItemCopyMatching(query as CFDictionary, nil)
        return status == errSecSuccess || status == errSecInteractionNotAllowed
    }

    func clearBiometricProtectedCredential() throws {
        try deleteData(account: AppConfiguration.Keychain.biometricRefreshTokenAccount)
    }

    func clearAllSessionCredentials() throws {
        try deleteData(account: AppConfiguration.Keychain.accessTokenAccount)
        try deleteData(account: AppConfiguration.Keychain.refreshTokenAccount)
        try deleteData(account: AppConfiguration.Keychain.userProfileAccount)
        try deleteData(account: AppConfiguration.Keychain.biometricRefreshTokenAccount)
    }

    // MARK: - Private Crypto & Keychain Helpers

    private func hashPIN(_ pin: String, salt: Data) -> Data {
        var input = Data()
        input.append(salt)
        input.append(Data(pin.utf8))
        let digest = SHA256.hash(data: input)
        return Data(digest)
    }

    private func generateRandomSalt(byteCount: Int) throws -> Data {
        var bytes = [UInt8](repeating: 0, count: byteCount)
        let status = SecRandomCopyBytes(kSecRandomDefault, byteCount, &bytes)
        guard status == errSecSuccess else {
            throw KeychainError.unexpectedStatus(status)
        }
        return Data(bytes)
    }

    private func constantTimeEquals(_ lhs: Data, _ rhs: Data) -> Bool {
        guard lhs.count == rhs.count else { return false }
        var diff: UInt8 = 0
        for (a, b) in zip(lhs, rhs) {
            diff |= a ^ b
        }
        return diff == 0
    }

    private func storeData(_ data: Data, account: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        SecItemDelete(query as CFDictionary)

        var attributes = query
        attributes[kSecValueData as String] = data
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly

        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw KeychainError.unexpectedStatus(status)
        }
    }

    private func readData(account: String) throws -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess else {
            throw KeychainError.unexpectedStatus(status)
        }
        return result as? Data
    }

    private func deleteData(account: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unexpectedStatus(status)
        }
    }
}

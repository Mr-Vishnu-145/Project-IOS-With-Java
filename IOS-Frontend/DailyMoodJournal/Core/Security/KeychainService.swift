import CryptoKit
import Foundation
import Security

/// Abstraction for secure local credential storage (used for an optional user-defined App PIN).
protocol SecureCredentialStore: Sendable {
    func hasAppPIN() -> Bool
    func saveAppPIN(_ pin: String) throws
    func verifyAppPIN(_ pin: String) -> Bool
    func clearAppPIN() throws
}

enum KeychainError: LocalizedError {
    case invalidPINFormat
    case unexpectedStatus(OSStatus)
    case encodingError

    var errorDescription: String? {
        switch self {
        case .invalidPINFormat:
            return "PIN must be \(AppConfiguration.minPINLength) to \(AppConfiguration.maxPINLength) digits."
        case .unexpectedStatus(let status):
            return "Keychain operation failed (status \(status))."
        case .encodingError:
            return "Could not encode security credential."
        }
    }
}

/// Keychain-backed credential store for an optional user-configured App PIN.
///
/// No PIN or password is ever hardcoded. When the user chooses to set an App PIN,
/// a cryptographically random 16-byte salt is generated and the salted SHA-256 digest
/// is saved into the iOS Keychain with `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`.
final class KeychainService: SecureCredentialStore, @unchecked Sendable {

    private let service: String

    init(service: String = AppConfiguration.Keychain.service) {
        self.service = service
    }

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

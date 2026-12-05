import Foundation

struct AuthUserProfile: Codable, Equatable, Sendable {
    let id: String
    let email: String
    let displayName: String
    let role: String
    let status: String
    let createdAt: Date?
    let lastLoginAt: Date?

    var isAdmin: Bool {
        role.uppercased() == "ADMIN"
    }
}

struct AuthSessionResponse: Codable, Equatable, Sendable {
    let accessToken: String?
    let tokenType: String?
    let expiresAt: Date?
    let user: AuthUserProfile
    let refreshToken: String?
    let refreshExpiresAt: Date?
}

struct GenericMessagePayload: Codable, Equatable, Sendable {
    let message: String
}

enum PasswordStrengthLevel: Int, Comparable, Sendable {
    case weak = 1
    case fair = 2
    case good = 3
    case strong = 4

    static func < (lhs: PasswordStrengthLevel, rhs: PasswordStrengthLevel) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    var label: String {
        switch self {
        case .weak: return "Weak"
        case .fair: return "Fair"
        case .good: return "Good"
        case .strong: return "Strong"
        }
    }

    var progress: Double {
        Double(rawValue) / 4.0
    }
}

struct PasswordStrengthAssessment: Equatable, Sendable {
    let hasMinLength: Bool
    let hasUppercase: Bool
    let hasLowercase: Bool
    let hasDigit: Bool
    let hasSpecialCharacter: Bool

    var meetsRequiredPolicy: Bool {
        hasMinLength && hasUppercase && hasLowercase && hasDigit
    }

    var level: PasswordStrengthLevel {
        var score = 0
        if hasMinLength { score += 1 }
        if hasUppercase && hasLowercase { score += 1 }
        if hasDigit { score += 1 }
        if hasSpecialCharacter && hasMinLength { score += 1 }
        switch score {
        case 4: return .strong
        case 3: return .good
        case 2: return .fair
        default: return .weak
        }
    }
}

enum AuthValidation {

    private static let emailRegex = #"^[A-Z0-9a-z._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$"#

    static func normalizedEmail(_ email: String) -> String {
        email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    static func isValidEmail(_ email: String) -> Bool {
        let cleaned = normalizedEmail(email)
        return cleaned.range(of: emailRegex, options: .regularExpression) != nil
    }

    static func validateDisplayName(_ rawName: String) -> String? {
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return "Please enter your full name."
        }
        if trimmed.count < 2 || trimmed.count > 100 {
            return "Full name must be between 2 and 100 characters."
        }
        return nil
    }

    static func assessPassword(_ password: String) -> PasswordStrengthAssessment {
        let hasUpper = password.unicodeScalars.contains { CharacterSet.uppercaseLetters.contains($0) }
        let hasLower = password.unicodeScalars.contains { CharacterSet.lowercaseLetters.contains($0) }
        let hasDigit = password.unicodeScalars.contains { CharacterSet.decimalDigits.contains($0) }
        let specialSet = CharacterSet.alphanumerics.inverted
        let hasSpecial = password.unicodeScalars.contains { specialSet.contains($0) }

        return PasswordStrengthAssessment(
            hasMinLength: password.count >= 8 && password.count <= 100,
            hasUppercase: hasUpper,
            hasLowercase: hasLower,
            hasDigit: hasDigit,
            hasSpecialCharacter: hasSpecial
        )
    }
}

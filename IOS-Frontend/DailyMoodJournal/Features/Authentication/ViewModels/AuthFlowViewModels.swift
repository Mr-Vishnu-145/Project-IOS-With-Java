import Foundation
import Observation

@MainActor
@Observable
final class LoginViewModel {
    var email: String
    var password: String = ""
    var isPasswordVisible: Bool = false
    private(set) var isSubmitting: Bool = false
    private(set) var emailError: String?
    private(set) var passwordError: String?
    private(set) var serverErrorMessage: String?

    private let authSessionManager: AuthSessionManager

    init(authSessionManager: AuthSessionManager) {
        self.authSessionManager = authSessionManager
        self.email = authSessionManager.rememberedEmail
    }

    func submit() async -> Bool {
        guard !isSubmitting else { return false }
        emailError = nil
        passwordError = nil
        serverErrorMessage = nil

        let trimmedEmail = AuthValidation.normalizedEmail(email)
        if !AuthValidation.isValidEmail(trimmedEmail) {
            emailError = "Please enter a valid email address."
        }
        if password.isEmpty {
            passwordError = "Please enter your password."
        }

        guard emailError == nil && passwordError == nil else {
            return false
        }

        isSubmitting = true
        defer { isSubmitting = false }

        do {
            try await authSessionManager.login(email: trimmedEmail, password: password)
            password = ""
            return true
        } catch {
            serverErrorMessage = error.localizedDescription
            return false
        }
    }

    func signInWithGoogle() async -> Bool {
        guard !isSubmitting else { return false }
        emailError = nil
        passwordError = nil
        serverErrorMessage = nil

        isSubmitting = true
        defer { isSubmitting = false }

        do {
            try await authSessionManager.loginWithGoogle()
            password = ""
            return true
        } catch is CancellationError {
            serverErrorMessage = "Google sign-in was cancelled."
            return false
        } catch {
            serverErrorMessage = error.localizedDescription
            return false
        }
    }
}

@MainActor
@Observable
final class SignupViewModel {
    var fullName: String = ""
    var email: String = ""
    var password: String = ""
    var confirmPassword: String = ""
    var isPasswordVisible: Bool = false
    var isConfirmPasswordVisible: Bool = false
    var acceptedPrivacyNotice: Bool = false

    private(set) var isSubmitting: Bool = false
    private(set) var nameError: String?
    private(set) var emailError: String?
    private(set) var passwordError: String?
    private(set) var confirmPasswordError: String?
    private(set) var privacyAgreementError: String?
    private(set) var serverErrorMessage: String?

    private let authSessionManager: AuthSessionManager

    init(authSessionManager: AuthSessionManager) {
        self.authSessionManager = authSessionManager
    }

    var passwordStrength: PasswordStrengthAssessment {
        AuthValidation.assessPassword(password)
    }

    func submit() async -> Bool {
        guard !isSubmitting else { return false }
        nameError = nil
        emailError = nil
        passwordError = nil
        confirmPasswordError = nil
        privacyAgreementError = nil
        serverErrorMessage = nil

        if let nameValidation = AuthValidation.validateDisplayName(fullName) {
            nameError = nameValidation
        }

        let trimmedEmail = AuthValidation.normalizedEmail(email)
        if !AuthValidation.isValidEmail(trimmedEmail) {
            emailError = "Please enter a valid email address."
        }

        if !passwordStrength.meetsRequiredPolicy {
            passwordError = "Password must be at least 8 characters and include uppercase, lowercase, and a number."
        }

        if confirmPassword != password || confirmPassword.isEmpty {
            confirmPasswordError = "Passwords do not match."
        }

        if !acceptedPrivacyNotice {
            privacyAgreementError = "Please review and acknowledge the privacy notice before creating your account."
        }

        guard nameError == nil,
              emailError == nil,
              passwordError == nil,
              confirmPasswordError == nil,
              privacyAgreementError == nil else {
            return false
        }

        isSubmitting = true
        defer { isSubmitting = false }

        do {
            try await authSessionManager.signup(
                displayName: fullName.trimmingCharacters(in: .whitespacesAndNewlines),
                email: trimmedEmail,
                password: password
            )
            password = ""
            confirmPassword = ""
            return true
        } catch {
            serverErrorMessage = error.localizedDescription
            return false
        }
    }
}

@MainActor
@Observable
final class PasswordRecoveryViewModel {
    var email: String = ""
    var resetToken: String = ""
    var newPassword: String = ""
    var confirmPassword: String = ""
    var isPasswordVisible: Bool = false

    private(set) var isSubmitting: Bool = false
    private(set) var errorMessage: String?
    private(set) var successMessage: String?
    private(set) var didCompleteReset: Bool = false
    private(set) var lastResetRequestDate: Date?

    private let authService: any AuthServicing
    private let resendCooldownSeconds: TimeInterval = 30

    init(authService: any AuthServicing = RemoteAuthService(), initialEmail: String = "") {
        self.authService = authService
        self.email = initialEmail
    }

    var passwordStrength: PasswordStrengthAssessment {
        AuthValidation.assessPassword(newPassword)
    }

    func remainingCooldownSeconds(at date: Date = Date()) -> Int {
        guard let lastResetRequestDate else { return 0 }
        let remaining = Int(ceil(resendCooldownSeconds - date.timeIntervalSince(lastResetRequestDate)))
        return max(0, remaining)
    }

    func requestResetEmail(at date: Date = Date()) async -> Bool {
        guard !isSubmitting else { return false }
        errorMessage = nil
        successMessage = nil

        let waitSeconds = remainingCooldownSeconds(at: date)
        if waitSeconds > 0 {
            errorMessage = "Please wait \(waitSeconds) seconds before requesting another reset email."
            return false
        }

        let trimmed = AuthValidation.normalizedEmail(email)
        guard AuthValidation.isValidEmail(trimmed) else {
            errorMessage = "Please enter a valid email address."
            return false
        }

        isSubmitting = true
        defer { isSubmitting = false }

        do {
            let message = try await authService.forgotPassword(email: trimmed)
            lastResetRequestDate = date
            successMessage = message
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func submitNewPassword() async -> Bool {
        guard !isSubmitting else { return false }
        errorMessage = nil
        successMessage = nil

        let trimmedToken = resetToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedToken.isEmpty else {
            errorMessage = "Please enter the reset token from your email."
            return false
        }

        guard passwordStrength.meetsRequiredPolicy else {
            errorMessage = "Password must be at least 8 characters with uppercase, lowercase, and a number."
            return false
        }

        guard newPassword == confirmPassword else {
            errorMessage = "New password and confirmation do not match."
            return false
        }

        isSubmitting = true
        defer { isSubmitting = false }

        do {
            let message = try await authService.resetPassword(token: trimmedToken, newPassword: newPassword)
            resetToken = ""
            newPassword = ""
            confirmPassword = ""
            didCompleteReset = true
            successMessage = message
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}

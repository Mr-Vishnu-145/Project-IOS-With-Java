import Foundation
import LocalAuthentication
import Observation

enum AuthSessionState: Equatable, Sendable {
    case restoring
    case unauthenticated
    case biometricLocked(user: AuthUserProfile)
    case authenticated(user: AuthUserProfile)

    var authenticatedUser: AuthUserProfile? {
        if case .authenticated(let user) = self {
            return user
        }
        return nil
    }

    var lockedUser: AuthUserProfile? {
        if case .biometricLocked(let user) = self {
            return user
        }
        return nil
    }
}

/// Central authentication & session coordinator backed by Spring Boot JWT + refresh tokens
/// and Apple's Keychain + `LocalAuthentication` (Face ID).
@MainActor
@Observable
final class AuthSessionManager {

    // MARK: - Published State

    private(set) var authState: AuthSessionState = .restoring
    private(set) var isAuthenticating: Bool = false
    private(set) var isOfflineSession: Bool = false
    private(set) var biometricUnlockErrorMessage: String?
    private(set) var sessionNoticeMessage: String?
    private(set) var shouldOfferFaceIDSetup: Bool = false

    private(set) var isBiometricSessionEnabled: Bool {
        didSet {
            userDefaults.set(
                isBiometricSessionEnabled,
                forKey: AppConfiguration.StorageKeys.faceIDSessionUnlockEnabled
            )
        }
    }

    var rememberedEmail: String {
        get { userDefaults.string(forKey: AppConfiguration.StorageKeys.rememberedEmail) ?? "" }
        set { userDefaults.set(newValue, forKey: AppConfiguration.StorageKeys.rememberedEmail) }
    }

    // MARK: - Dependencies

    private let authService: any AuthServicing
    private let googleFirebaseProvider: any GoogleFirebaseAuthenticating
    private let sessionStore: any AuthSessionStoring
    private let biometricService: any BiometricAuthenticating
    private let userDefaults: UserDefaults
    private let notificationCenter: NotificationCenter
    private var expiryObserver: NotificationToken?
    private var activeRefreshTask: Task<String, Error>?

    init(
        authService: any AuthServicing = RemoteAuthService(),
        googleFirebaseProvider: any GoogleFirebaseAuthenticating = GoogleFirebaseAuthProvider(),
        sessionStore: any AuthSessionStoring = KeychainService(),
        biometricService: any BiometricAuthenticating = BiometricService(),
        userDefaults: UserDefaults = .standard,
        notificationCenter: NotificationCenter = .default
    ) {
        self.authService = authService
        self.googleFirebaseProvider = googleFirebaseProvider
        self.sessionStore = sessionStore
        self.biometricService = biometricService
        self.userDefaults = userDefaults
        self.notificationCenter = notificationCenter
        self.isBiometricSessionEnabled = userDefaults.bool(
            forKey: AppConfiguration.StorageKeys.faceIDSessionUnlockEnabled
        )

        self.expiryObserver = NotificationToken(
            notificationCenter: notificationCenter,
            name: AppConfiguration.authSessionDidExpireNotification
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.handleRemoteSessionExpired()
            }
        }
    }

    // MARK: - Computed Capabilities

    var biometricAvailability: BiometricAvailability {
        biometricService.checkAvailability()
    }

    var canUseFaceIDSessionUnlock: Bool {
        biometricAvailability.isAvailable && sessionStore.readRefreshToken() != nil
    }

    var activeAccessToken: String? {
        guard case .authenticated = authState else {
            return nil
        }
        return sessionStore.readAccessToken()
    }

    // MARK: - Session Restoration & Lifecycle

    func restoreSessionOnLaunch() async {
        guard let accessToken = sessionStore.readAccessToken() else {
            authState = .unauthenticated
            return
        }

        let cachedUser = sessionStore.readCachedUserProfile()

        if isBiometricSessionEnabled, let cachedUser {
            // Require Face ID verification before revealing protected screens
            authState = .biometricLocked(user: cachedUser)
            return
        }

        await validateAndActivateStoredSession(accessToken: accessToken, cachedUser: cachedUser)
    }

    private func validateAndActivateStoredSession(
        accessToken: String,
        cachedUser: AuthUserProfile?
    ) async {
        do {
            let liveUser = try await authService.fetchCurrentProfile(accessToken: accessToken)
            try? sessionStore.saveSessionTokens(
                accessToken: accessToken,
                refreshToken: sessionStore.readRefreshToken(),
                user: liveUser
            )
            isOfflineSession = false
            authState = .authenticated(user: liveUser)
        } catch let error as AuthError where error.isAuthenticationRejection {
            if case .accountSuspended = error {
                expireSessionToLogin(message: error.localizedDescription)
                return
            }

            if sessionStore.readRefreshToken() != nil {
                do {
                    _ = try await refreshAccessTokenForAPI()
                    return
                } catch let refreshErr as AuthError where refreshErr.isAuthenticationRejection {
                    return
                } catch {
                    expireSessionToLogin(message: "Your session could not be verified. Please sign in again.")
                    return
                }
            }
            expireSessionToLogin(message: error.localizedDescription)
        } catch {
            if let cachedUser {
                isOfflineSession = true
                authState = .authenticated(user: cachedUser)
            } else {
                isOfflineSession = false
                authState = .unauthenticated
            }
        }
    }

    // MARK: - Login / Signup / Refresh / Logout

    func login(email: String, password: String) async throws {
        isAuthenticating = true
        sessionNoticeMessage = nil
        biometricUnlockErrorMessage = nil
        defer { isAuthenticating = false }

        let response = try await authService.login(email: email, password: password)
        rememberedEmail = response.user.email
        try persistAuthenticatedSession(response, isFreshSignIn: true)
    }

    func loginWithGoogle() async throws {
        isAuthenticating = true
        sessionNoticeMessage = nil
        biometricUnlockErrorMessage = nil
        defer { isAuthenticating = false }

        let firebaseIDToken = try await googleFirebaseProvider.signInAndFetchFirebaseIDToken()
        do {
            let response = try await authService.loginWithFirebase(idToken: firebaseIDToken)
            rememberedEmail = response.user.email
            try persistAuthenticatedSession(response, isFreshSignIn: true)
        } catch {
            // Do not leave an unverified Google/Firebase session active if backend verification fails
            googleFirebaseProvider.signOut()
            throw error
        }
    }

    func signup(displayName: String, email: String, password: String) async throws {
        isAuthenticating = true
        sessionNoticeMessage = nil
        biometricUnlockErrorMessage = nil
        defer { isAuthenticating = false }

        let response = try await authService.signup(displayName: displayName, email: email, password: password)
        rememberedEmail = response.user.email
        try persistAuthenticatedSession(response, isFreshSignIn: true)
    }

    func refreshAccessTokenForAPI() async throws -> String {
        if let activeRefreshTask {
            return try await activeRefreshTask.value
        }

        let task = Task<String, Error> { @MainActor in
            guard let refreshToken = sessionStore.readRefreshToken() else {
                expireSessionToLogin(message: "Your session has expired. Please sign in again.")
                throw AuthError.invalidCredentials("Session expired.")
            }

            do {
                let refreshed = try await authService.refresh(refreshToken: refreshToken)
                try Task.checkCancellation()
                try persistAuthenticatedSession(refreshed, isFreshSignIn: false)
                guard let newAccess = refreshed.accessToken else {
                    throw AuthError.server("Missing access token in refresh response.")
                }
                return newAccess
            } catch let err as AuthError where err.isAuthenticationRejection {
                expireSessionToLogin(message: err.localizedDescription)
                throw err
            }
        }

        activeRefreshTask = task
        defer { activeRefreshTask = nil }
        return try await task.value
    }

    func logout(notifyServer: Bool = true) async {
        activeRefreshTask?.cancel()
        activeRefreshTask = nil
        let accessToken = sessionStore.readAccessToken()
        let refreshToken = sessionStore.readRefreshToken()

        if notifyServer {
            await authService.logout(accessToken: accessToken, refreshToken: refreshToken)
        }

        googleFirebaseProvider.signOut()
        try? sessionStore.clearAllSessionCredentials()
        JournalExportService.clearTemporaryExportFiles()
        isBiometricSessionEnabled = false
        isOfflineSession = false
        shouldOfferFaceIDSetup = false
        biometricUnlockErrorMessage = nil
        sessionNoticeMessage = nil
        WidgetSnapshotStore.save(.empty)
        authState = .unauthenticated
    }

    // MARK: - Native Face ID Setup & Unlock

    func enableFaceIDSessionUnlock() async throws {
        guard biometricAvailability.isAvailable else {
            throw KeychainError.accessControlCreationFailed
        }
        guard let refreshToken = sessionStore.readRefreshToken() else {
            throw AuthError.invalidCredentials("Please sign in again before enabling Face ID.")
        }

        let (result, _) = await biometricService.authenticateForKeychainAccess(
            reason: "Enable \(biometricAvailability.displayName) to unlock your journal session on this device."
        )

        switch result {
        case .authenticated:
            try sessionStore.saveBiometricProtectedRefreshToken(refreshToken)
            isBiometricSessionEnabled = true
            shouldOfferFaceIDSetup = false
            userDefaults.set(true, forKey: AppConfiguration.StorageKeys.hasDismissedFaceIDOptIn)
        case .cancelled:
            throw AuthError.validation("Face ID setup was cancelled.")
        case .fallbackRequested:
            throw AuthError.validation("Use your account password instead.")
        case .lockout:
            throw AuthError.validation("Biometrics are temporarily locked. Unlock your device passcode first.")
        case .unavailable(let reason), .failed(let reason):
            throw AuthError.validation(reason)
        }
    }

    func disableFaceIDSessionUnlock() throws {
        try sessionStore.clearBiometricProtectedCredential()
        isBiometricSessionEnabled = false
    }

    func dismissFaceIDOptInPrompt() {
        shouldOfferFaceIDSetup = false
        userDefaults.set(true, forKey: AppConfiguration.StorageKeys.hasDismissedFaceIDOptIn)
    }

    func lockCurrentSessionForBiometricEntry() {
        guard isBiometricSessionEnabled, let user = authState.authenticatedUser else {
            return
        }
        biometricUnlockErrorMessage = nil
        authState = .biometricLocked(user: user)
    }

    func handleSceneDidEnterBackground(lockBehavior: AppLockBehavior, at date: Date = Date()) {
        guard isBiometricSessionEnabled, case .authenticated = authState else { return }
        userDefaults.set(date.timeIntervalSince1970, forKey: AppConfiguration.StorageKeys.lastBackgroundTimestamp)
        if lockBehavior == .immediate {
            lockCurrentSessionForBiometricEntry()
        }
    }

    func handleSceneDidBecomeActive(lockBehavior: AppLockBehavior, at date: Date = Date()) {
        if isOfflineSession, case .authenticated = authState {
            Task { @MainActor [weak self] in
                await self?.revalidateOfflineSession()
            }
        }
        guard isBiometricSessionEnabled, case .authenticated = authState else { return }
        guard let graceSeconds = lockBehavior.gracePeriodSeconds else {
            return
        }
        let lastTimestamp = userDefaults.double(forKey: AppConfiguration.StorageKeys.lastBackgroundTimestamp)
        if lastTimestamp > 0, (date.timeIntervalSince1970 - lastTimestamp) >= graceSeconds {
            lockCurrentSessionForBiometricEntry()
        }
    }

    func revalidateOfflineSession() async {
        guard isOfflineSession,
              case .authenticated(let cachedUser) = authState,
              let accessToken = sessionStore.readAccessToken() else {
            return
        }
        await validateAndActivateStoredSession(accessToken: accessToken, cachedUser: cachedUser)
    }

    func unlockSessionWithFaceID() async {
        guard !isAuthenticating else { return }
        guard case .biometricLocked(let user) = authState else { return }

        isAuthenticating = true
        biometricUnlockErrorMessage = nil
        defer { isAuthenticating = false }

        let (bioResult, context) = await biometricService.authenticateForKeychainAccess(
            reason: "Unlock your Daily Mood & Journal Reflection Log session."
        )

        switch bioResult {
        case .authenticated:
            break
        case .cancelled:
            biometricUnlockErrorMessage = "Biometric unlock cancelled. Try again or sign in with your password."
            return
        case .fallbackRequested:
            fallbackToPasswordAuthentication(message: nil)
            return
        case .lockout:
            biometricUnlockErrorMessage = "Too many failed Face ID attempts. Please sign in with your password."
            return
        case .unavailable(let reason), .failed(let reason):
            biometricUnlockErrorMessage = reason
            return
        }

        do {
            guard let bioRefreshToken = try sessionStore.readBiometricProtectedRefreshToken(using: context) else {
                handleBiometricEnrollmentChanged()
                return
            }

            let refreshed = try await authService.refresh(refreshToken: bioRefreshToken)
            try persistAuthenticatedSession(refreshed, isFreshSignIn: false)
        } catch let keychainError as KeychainError where keychainError == .biometricCredentialInvalidated {
            handleBiometricEnrollmentChanged()
        } catch let authError as AuthError where authError.isAuthenticationRejection {
            // Backend revoked session or suspended account
            expireSessionToLogin(message: authError.localizedDescription)
        } catch let authError as AuthError {
            if authError.isNetworkCondition, sessionStore.readAccessToken() != nil {
                // Local biometric succeeded while offline
                isOfflineSession = true
                authState = .authenticated(user: user)
            } else {
                biometricUnlockErrorMessage = authError.localizedDescription
            }
        } catch {
            biometricUnlockErrorMessage = error.localizedDescription
        }
    }

    func fallbackToPasswordAuthentication(message: String?) {
        biometricUnlockErrorMessage = nil
        sessionNoticeMessage = message
        authState = .unauthenticated
    }

    func clearTransientNotice() {
        sessionNoticeMessage = nil
        biometricUnlockErrorMessage = nil
    }

    // MARK: - Private Helpers

    private func persistAuthenticatedSession(_ response: AuthSessionResponse, isFreshSignIn: Bool) throws {
        guard let accessToken = response.accessToken, !accessToken.isBlankOrEmpty else {
            throw AuthError.server("Server did not issue a valid access token.")
        }

        let previousUserID = authState.authenticatedUser?.id ?? sessionStore.readCachedUserProfile()?.id
        let isSwitchingAccount = previousUserID != nil && previousUserID != response.user.id
        if isSwitchingAccount {
            WidgetSnapshotStore.save(.empty)
            JournalExportService.clearTemporaryExportFiles()
            try? sessionStore.clearBiometricProtectedCredential()
            isBiometricSessionEnabled = false
        }

        try sessionStore.saveSessionTokens(
            accessToken: accessToken,
            refreshToken: response.refreshToken,
            user: response.user
        )

        if isBiometricSessionEnabled, let rotatedRefresh = response.refreshToken {
            try? sessionStore.saveBiometricProtectedRefreshToken(rotatedRefresh)
        }

        if isFreshSignIn {
            let dismissed = userDefaults.bool(forKey: AppConfiguration.StorageKeys.hasDismissedFaceIDOptIn)
            shouldOfferFaceIDSetup = !isBiometricSessionEnabled && !dismissed && biometricAvailability.isAvailable
        }

        isOfflineSession = false
        authState = .authenticated(user: response.user)
    }

    private func handleRemoteSessionExpired() async {
        guard case .authenticated = authState else { return }
        do {
            _ = try await refreshAccessTokenForAPI()
        } catch {
            // `refreshAccessTokenForAPI` already transitions safely to `.unauthenticated`
        }
    }

    private func handleBiometricEnrollmentChanged() {
        try? sessionStore.clearBiometricProtectedCredential()
        isBiometricSessionEnabled = false
        expireSessionToLogin(
            message: "Biometric enrollment changed on this device. Please sign in with your password."
        )
    }

    private func expireSessionToLogin(message: String) {
        activeRefreshTask?.cancel()
        activeRefreshTask = nil
        googleFirebaseProvider.signOut()
        try? sessionStore.clearAllSessionCredentials()
        JournalExportService.clearTemporaryExportFiles()
        WidgetSnapshotStore.save(.empty)
        isBiometricSessionEnabled = false
        isOfflineSession = false
        shouldOfferFaceIDSetup = false
        biometricUnlockErrorMessage = nil
        sessionNoticeMessage = message
        authState = .unauthenticated
    }
}

private extension String {
    var isBlankOrEmpty: Bool {
        trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

import LocalAuthentication
import XCTest
@testable import DailyMoodJournal

// MARK: - Auth & Biometric Test Doubles

private final class MockAuthService: AuthServicing, @unchecked Sendable {
    var signupResult: Result<AuthSessionResponse, Error>?
    var loginResult: Result<AuthSessionResponse, Error>?
    var firebaseLoginResult: Result<AuthSessionResponse, Error>?
    var refreshResult: Result<AuthSessionResponse, Error>?
    var profileResult: Result<AuthUserProfile, Error>?
    var forgotPasswordResult: Result<String, Error> = .success("If an account exists, reset instructions have been sent.")
    var resetPasswordResult: Result<String, Error> = .success("Password updated.")

    private(set) var logoutCalledCount = 0
    private(set) var refreshCalledCount = 0
    var yieldDuringRefresh: Bool = false
    private(set) var lastLogoutAccessToken: String?
    private(set) var lastLogoutRefreshToken: String?
    private(set) var lastFirebaseIDToken: String?

    func signup(displayName: String, email: String, password: String) async throws -> AuthSessionResponse {
        if let signupResult { return try signupResult.get() }
        throw AuthError.server("Unconfigured mock")
    }

    func login(email: String, password: String) async throws -> AuthSessionResponse {
        if let loginResult { return try loginResult.get() }
        throw AuthError.invalidCredentials("Invalid email or password.")
    }

    func loginWithFirebase(idToken: String) async throws -> AuthSessionResponse {
        lastFirebaseIDToken = idToken
        if let firebaseLoginResult { return try firebaseLoginResult.get() }
        throw AuthError.serviceUnavailable("Google Sign-In backend verification endpoint is not configured.")
    }

    func refresh(refreshToken: String) async throws -> AuthSessionResponse {
        refreshCalledCount += 1
        if yieldDuringRefresh {
            await Task.yield()
        }
        if let refreshResult { return try refreshResult.get() }
        throw AuthError.invalidCredentials("Refresh session expired.")
    }

    func logout(accessToken: String?, refreshToken: String?) async {
        logoutCalledCount += 1
        lastLogoutAccessToken = accessToken
        lastLogoutRefreshToken = refreshToken
    }

    func fetchCurrentProfile(accessToken: String) async throws -> AuthUserProfile {
        if let profileResult { return try profileResult.get() }
        throw AuthError.invalidCredentials("Expired token")
    }

    func forgotPassword(email: String) async throws -> String {
        try forgotPasswordResult.get()
    }

    func resetPassword(token: String, newPassword: String) async throws -> String {
        try resetPasswordResult.get()
    }
}

private final class InMemoryAuthSessionStore: AuthSessionStoring, @unchecked Sendable {
    var accessToken: String?
    var refreshToken: String?
    var userProfile: AuthUserProfile?
    var biometricRefreshToken: String?
    var simulateBiometricInvalidated: Bool = false

    func saveSessionTokens(accessToken: String, refreshToken: String?, user: AuthUserProfile) throws {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.userProfile = user
    }

    func readAccessToken() -> String? { accessToken }
    func readRefreshToken() -> String? { refreshToken }
    func readCachedUserProfile() -> AuthUserProfile? { userProfile }

    func saveBiometricProtectedRefreshToken(_ refreshToken: String) throws {
        self.biometricRefreshToken = refreshToken
        self.simulateBiometricInvalidated = false
    }

    func readBiometricProtectedRefreshToken(using context: LAContext?) throws -> String? {
        if simulateBiometricInvalidated {
            throw KeychainError.biometricCredentialInvalidated
        }
        return biometricRefreshToken
    }

    func hasBiometricProtectedCredential() -> Bool {
        biometricRefreshToken != nil
    }

    func clearBiometricProtectedCredential() throws {
        biometricRefreshToken = nil
    }

    func clearAllSessionCredentials() throws {
        accessToken = nil
        refreshToken = nil
        userProfile = nil
        biometricRefreshToken = nil
    }
}

private final class InMemorySecureCredentialStore: SecureCredentialStore, @unchecked Sendable {
    var storedPIN: String?
    var lockoutState: PINLockoutState = .clean

    func hasAppPIN() -> Bool { storedPIN != nil }

    func saveAppPIN(_ pin: String) throws {
        let trimmed = pin.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 4, trimmed.count <= 8, trimmed.allSatisfy(\.isNumber) else {
            throw KeychainError.invalidPINFormat
        }
        storedPIN = trimmed
        lockoutState = .clean
    }

    func verifyAppPIN(_ pin: String) -> Bool {
        guard let storedPIN else { return false }
        return storedPIN == pin.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func clearAppPIN() throws {
        storedPIN = nil
        lockoutState = .clean
    }

    func readPINLockoutState() -> PINLockoutState { lockoutState }

    func savePINLockoutState(_ state: PINLockoutState) throws {
        lockoutState = state
    }

    func clearPINLockoutState() throws {
        lockoutState = .clean
    }
}

private final class MockURLProtocol: URLProtocol {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var _handlers: [(URLRequest) throws -> (HTTPURLResponse, Data)] = []
    nonisolated(unsafe) private static var _recordedRequests: [URLRequest] = []

    static func enqueue(_ handler: @escaping (URLRequest) throws -> (HTTPURLResponse, Data)) {
        lock.lock()
        defer { lock.unlock() }
        _handlers.append(handler)
    }

    static func reset() {
        lock.lock()
        defer { lock.unlock() }
        _handlers.removeAll()
        _recordedRequests.removeAll()
    }

    static var recordedRequests: [URLRequest] {
        lock.lock()
        defer { lock.unlock() }
        return _recordedRequests
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.lock.lock()
        Self._recordedRequests.append(request)
        let handler = Self._handlers.isEmpty ? nil : Self._handlers.removeFirst()
        Self.lock.unlock()

        guard let handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }

        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

private final class MockBiometricAuthenticator: BiometricAuthenticating, @unchecked Sendable {
    var availability: BiometricAvailability = .faceID
    var passcodeAvailable: Bool = true
    var biometricResult: BiometricAuthResult = .authenticated
    var passcodeResult: BiometricAuthResult = .authenticated

    func checkAvailability() -> BiometricAvailability { availability }
    func canEvaluateDevicePasscode() -> Bool { passcodeAvailable }
    func authenticateWithBiometrics(reason: String) async -> BiometricAuthResult { biometricResult }
    func authenticateWithDevicePasscode(reason: String) async -> BiometricAuthResult { passcodeResult }
    func authenticateForKeychainAccess(reason: String) async -> (BiometricAuthResult, LAContext?) {
        (biometricResult, biometricResult == .authenticated ? LAContext() : nil)
    }
}

private final class MockGoogleFirebaseProvider: GoogleFirebaseAuthenticating, @unchecked Sendable {
    var tokenResult: Result<String, Error> = .success("mock-firebase-id-token")
    private(set) var signOutCalledCount = 0

    func signInAndFetchFirebaseIDToken() async throws -> String {
        try tokenResult.get()
    }

    func signOut() {
        signOutCalledCount += 1
    }
}

// MARK: - Auth & Face ID Tests

@MainActor
final class AuthenticationTests: XCTestCase {

    private var suiteName: String!
    private var testDefaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "AuthenticationTests.\(UUID().uuidString)"
        testDefaults = UserDefaults(suiteName: suiteName)!
    }

    override func tearDown() {
        testDefaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    private func sampleUser(id: String = "user-1", email: String = "alex@dailymood.app") -> AuthUserProfile {
        AuthUserProfile(
            id: id,
            email: email,
            displayName: "Alex",
            role: "USER",
            status: "ACTIVE",
            createdAt: Date(),
            lastLoginAt: Date()
        )
    }

    func testSignupAndLoginValidationRules() async {
        let authService = MockAuthService()
        let store = InMemoryAuthSessionStore()
        let bio = MockBiometricAuthenticator()
        let manager = AuthSessionManager(
            authService: authService,
            googleFirebaseProvider: MockGoogleFirebaseProvider(),
            sessionStore: store,
            biometricService: bio,
            userDefaults: testDefaults
        )

        let signupVM = SignupViewModel(authSessionManager: manager)
        signupVM.fullName = "  "
        signupVM.email = "invalid-email"
        signupVM.password = "weak"
        signupVM.confirmPassword = "mismatch"
        signupVM.acceptedPrivacyNotice = false

        let invalidResult = await signupVM.submit()
        XCTAssertFalse(invalidResult)
        XCTAssertNotNil(signupVM.nameError)
        XCTAssertNotNil(signupVM.emailError)
        XCTAssertNotNil(signupVM.passwordError)
        XCTAssertNotNil(signupVM.confirmPasswordError)
        XCTAssertNotNil(signupVM.privacyAgreementError)

        let strong = AuthValidation.assessPassword("CalmJournal2026!")
        XCTAssertTrue(strong.meetsRequiredPolicy)
        XCTAssertEqual(strong.level, .strong)

        let loginVM = LoginViewModel(authSessionManager: manager)
        loginVM.email = "alex@dailymood.app"
        loginVM.password = "WrongPassword1!"
        authService.loginResult = .failure(AuthError.invalidCredentials("Invalid email or password."))
        let loginFailed = await loginVM.submit()
        XCTAssertFalse(loginFailed)
        XCTAssertEqual(loginVM.serverErrorMessage, "Invalid email or password.")
    }

    func testSuccessfulLoginKeychainPersistenceAndLogoutRevocation() async {
        let authService = MockAuthService()
        let store = InMemoryAuthSessionStore()
        let bio = MockBiometricAuthenticator()
        let manager = AuthSessionManager(
            authService: authService,
            googleFirebaseProvider: MockGoogleFirebaseProvider(),
            sessionStore: store,
            biometricService: bio,
            userDefaults: testDefaults
        )

        let user = sampleUser()
        authService.loginResult = .success(AuthSessionResponse(
            accessToken: "jwt-access-1",
            tokenType: "Bearer",
            expiresAt: Date().addingTimeInterval(3600),
            user: user,
            refreshToken: "refresh-1",
            refreshExpiresAt: Date().addingTimeInterval(86400)
        ))

        let loginVM = LoginViewModel(authSessionManager: manager)
        loginVM.email = "alex@dailymood.app"
        loginVM.password = "StrongPass123!"
        let ok = await loginVM.submit()

        XCTAssertTrue(ok)
        XCTAssertEqual(manager.authState, .authenticated(user: user))
        XCTAssertEqual(store.readAccessToken(), "jwt-access-1")
        XCTAssertEqual(store.readRefreshToken(), "refresh-1")
        XCTAssertTrue(manager.shouldOfferFaceIDSetup)

        await manager.logout()
        XCTAssertEqual(authService.logoutCalledCount, 1)
        XCTAssertEqual(authService.lastLogoutAccessToken, "jwt-access-1")
        XCTAssertEqual(authService.lastLogoutRefreshToken, "refresh-1")
        XCTAssertNil(store.readAccessToken())
        XCTAssertNil(store.readRefreshToken())
        XCTAssertNil(store.readCachedUserProfile())
        XCTAssertEqual(manager.authState, .unauthenticated)
    }

    func testFaceIDSetupSuccessCancellationUnavailableAndEnrollmentChangeFallback() async throws {
        let authService = MockAuthService()
        let store = InMemoryAuthSessionStore()
        let bio = MockBiometricAuthenticator()
        let manager = AuthSessionManager(
            authService: authService,
            googleFirebaseProvider: MockGoogleFirebaseProvider(),
            sessionStore: store,
            biometricService: bio,
            userDefaults: testDefaults
        )

        let user = sampleUser()
        try store.saveSessionTokens(accessToken: "jwt-1", refreshToken: "ref-1", user: user)
        authService.profileResult = .success(user)
        await manager.restoreSessionOnLaunch()
        XCTAssertEqual(manager.authState, .authenticated(user: user))

        // Enable Face ID requires real evaluation
        bio.biometricResult = .authenticated
        try await manager.enableFaceIDSessionUnlock()
        XCTAssertTrue(manager.isBiometricSessionEnabled)
        XCTAssertTrue(store.hasBiometricProtectedCredential())

        // Backgrounding immediately locks Face ID session
        let t0 = Date()
        manager.handleSceneDidEnterBackground(lockBehavior: .immediate, at: t0)
        XCTAssertEqual(manager.authState, .biometricLocked(user: user))

        // Cancelled Face ID keeps session strictly locked
        bio.biometricResult = .cancelled
        await manager.unlockSessionWithFaceID()
        XCTAssertEqual(manager.authState, .biometricLocked(user: user))
        XCTAssertNotNil(manager.biometricUnlockErrorMessage)

        // Enrollment change clears stale biometric key and falls back to password login
        bio.biometricResult = .authenticated
        store.simulateBiometricInvalidated = true
        await manager.unlockSessionWithFaceID()
        XCTAssertEqual(manager.authState, .unauthenticated)
        XCTAssertFalse(manager.isBiometricSessionEnabled)
        XCTAssertNotNil(manager.sessionNoticeMessage)

        // Successful Face ID unlock + backend refresh restores session
        store.simulateBiometricInvalidated = false
        try store.saveSessionTokens(accessToken: "jwt-1", refreshToken: "ref-2", user: user)
        bio.biometricResult = .authenticated
        try await manager.enableFaceIDSessionUnlock()
        manager.lockCurrentSessionForBiometricEntry()

        authService.refreshResult = .success(AuthSessionResponse(
            accessToken: "jwt-2",
            tokenType: "Bearer",
            expiresAt: Date().addingTimeInterval(3600),
            user: user,
            refreshToken: "ref-3",
            refreshExpiresAt: Date().addingTimeInterval(86400)
        ))
        await manager.unlockSessionWithFaceID()
        XCTAssertEqual(manager.authState, .authenticated(user: user))
        XCTAssertEqual(store.readAccessToken(), "jwt-2")
        XCTAssertEqual(store.readRefreshToken(), "ref-3")
    }

    func testSessionRestorationHandlesExpiredTokenRefreshAndNetworkOutage() async throws {
        let authService = MockAuthService()
        let store = InMemoryAuthSessionStore()
        let bio = MockBiometricAuthenticator()
        let manager = AuthSessionManager(
            authService: authService,
            googleFirebaseProvider: MockGoogleFirebaseProvider(),
            sessionStore: store,
            biometricService: bio,
            userDefaults: testDefaults
        )

        let user = sampleUser()
        try store.saveSessionTokens(accessToken: "expired-jwt", refreshToken: "valid-refresh", user: user)
        authService.profileResult = .failure(AuthError.invalidCredentials("Expired"))
        authService.refreshResult = .success(AuthSessionResponse(
            accessToken: "fresh-jwt",
            tokenType: "Bearer",
            expiresAt: Date().addingTimeInterval(3600),
            user: user,
            refreshToken: "fresh-refresh",
            refreshExpiresAt: Date().addingTimeInterval(86400)
        ))

        await manager.restoreSessionOnLaunch()
        XCTAssertEqual(manager.authState, .authenticated(user: user))
        XCTAssertEqual(store.readAccessToken(), "fresh-jwt")

        // Network outage preserves local cached authenticated session for offline journaling
        authService.profileResult = .failure(AuthError.networkUnavailable("Offline"))
        await manager.restoreSessionOnLaunch()
        XCTAssertEqual(manager.authState, .authenticated(user: user))

        // Revoked refresh token returns safely to login
        authService.profileResult = .failure(AuthError.invalidCredentials("Revoked"))
        authService.refreshResult = .failure(AuthError.invalidCredentials("Refresh invalid"))
        await manager.restoreSessionOnLaunch()
        XCTAssertEqual(manager.authState, .unauthenticated)
    }

    func testFaceIDUnavailableAndAfterOneMinuteGraceLock() async throws {
        let authService = MockAuthService()
        let store = InMemoryAuthSessionStore()
        let bio = MockBiometricAuthenticator()
        bio.availability = .unavailable(reason: "Face ID is not enrolled.")
        let manager = AuthSessionManager(
            authService: authService,
            googleFirebaseProvider: MockGoogleFirebaseProvider(),
            sessionStore: store,
            biometricService: bio,
            userDefaults: testDefaults
        )

        XCTAssertFalse(manager.canUseFaceIDSessionUnlock)

        let user = sampleUser()
        bio.availability = .faceID
        bio.biometricResult = .authenticated
        try store.saveSessionTokens(accessToken: "jwt", refreshToken: "ref", user: user)
        authService.profileResult = .success(user)
        await manager.restoreSessionOnLaunch()
        try await manager.enableFaceIDSessionUnlock()

        let t0 = Date()
        manager.handleSceneDidEnterBackground(lockBehavior: .afterOneMinute, at: t0)
        manager.handleSceneDidBecomeActive(lockBehavior: .afterOneMinute, at: t0.addingTimeInterval(30))
        XCTAssertEqual(manager.authState, .authenticated(user: user))

        manager.handleSceneDidBecomeActive(lockBehavior: .afterOneMinute, at: t0.addingTimeInterval(65))
        XCTAssertEqual(manager.authState, .biometricLocked(user: user))
    }

    func testConcurrentRefreshDeduplicatesSingleUseRefreshCalls() async throws {
        let authService = MockAuthService()
        authService.yieldDuringRefresh = true
        let store = InMemoryAuthSessionStore()
        let bio = MockBiometricAuthenticator()
        let manager = AuthSessionManager(
            authService: authService,
            googleFirebaseProvider: MockGoogleFirebaseProvider(),
            sessionStore: store,
            biometricService: bio,
            userDefaults: testDefaults
        )

        let user = sampleUser()
        try store.saveSessionTokens(accessToken: "expired-jwt", refreshToken: "ref-once", user: user)
        authService.refreshResult = .success(AuthSessionResponse(
            accessToken: "fresh-jwt",
            tokenType: "Bearer",
            expiresAt: Date().addingTimeInterval(3600),
            user: user,
            refreshToken: "ref-next",
            refreshExpiresAt: Date().addingTimeInterval(86400)
        ))

        async let firstToken = manager.refreshAccessTokenForAPI()
        async let secondToken = manager.refreshAccessTokenForAPI()
        let (t1, t2) = try await (firstToken, secondToken)

        XCTAssertEqual(t1, "fresh-jwt")
        XCTAssertEqual(t2, "fresh-jwt")
        XCTAssertEqual(authService.refreshCalledCount, 1)
        XCTAssertEqual(store.readRefreshToken(), "ref-next")
    }

    func testGoogleSignInExchangesFirebaseTokenStoresKeychainTokensAndCleansUpOnLogout() async {
        let authService = MockAuthService()
        let googleProvider = MockGoogleFirebaseProvider()
        let store = InMemoryAuthSessionStore()
        let bio = MockBiometricAuthenticator()
        let manager = AuthSessionManager(
            authService: authService,
            googleFirebaseProvider: googleProvider,
            sessionStore: store,
            biometricService: bio,
            userDefaults: testDefaults
        )

        let user = sampleUser(id: "google-user-1", email: "alex.google@dailymood.app")
        googleProvider.tokenResult = .success("firebase-id-token-123")
        authService.firebaseLoginResult = .success(AuthSessionResponse(
            accessToken: "app-jwt-google",
            tokenType: "Bearer",
            expiresAt: Date().addingTimeInterval(3600),
            user: user,
            refreshToken: "app-refresh-google",
            refreshExpiresAt: Date().addingTimeInterval(86400)
        ))

        let loginVM = LoginViewModel(authSessionManager: manager)
        let ok = await loginVM.signInWithGoogle()

        XCTAssertTrue(ok)
        XCTAssertNil(loginVM.serverErrorMessage)
        XCTAssertEqual(authService.lastFirebaseIDToken, "firebase-id-token-123")
        XCTAssertEqual(manager.authState, .authenticated(user: user))
        XCTAssertEqual(store.readAccessToken(), "app-jwt-google")
        XCTAssertEqual(store.readRefreshToken(), "app-refresh-google")

        await manager.logout()
        XCTAssertEqual(googleProvider.signOutCalledCount, 1)
        XCTAssertNil(store.readAccessToken())
        XCTAssertEqual(manager.authState, .unauthenticated)
    }

    func testGoogleSignInHandlesCancellationAndMissingBackendEndpoint() async {
        let authService = MockAuthService()
        let googleProvider = MockGoogleFirebaseProvider()
        let store = InMemoryAuthSessionStore()
        let bio = MockBiometricAuthenticator()
        let manager = AuthSessionManager(
            authService: authService,
            googleFirebaseProvider: googleProvider,
            sessionStore: store,
            biometricService: bio,
            userDefaults: testDefaults
        )

        // Cancelled flow surfaces error and leaves session unauthenticated
        googleProvider.tokenResult = .failure(AuthError.validation("Google sign-in was cancelled."))
        let loginVM = LoginViewModel(authSessionManager: manager)
        let cancelledOk = await loginVM.signInWithGoogle()
        XCTAssertFalse(cancelledOk)
        XCTAssertEqual(loginVM.serverErrorMessage, "Google sign-in was cancelled.")
        XCTAssertEqual(manager.authState, .unauthenticated)

        // Missing backend exchange endpoint signs out temporary Google/Firebase session
        googleProvider.tokenResult = .success("firebase-id-token-xyz")
        authService.firebaseLoginResult = .failure(
            AuthError.serviceUnavailable("Google Sign-In backend verification is not configured.")
        )
        let exchangeFailedOk = await loginVM.signInWithGoogle()
        XCTAssertFalse(exchangeFailedOk)
        XCTAssertEqual(googleProvider.signOutCalledCount, 1)
        XCTAssertNil(store.readAccessToken())
        XCTAssertEqual(manager.authState, .unauthenticated)
    }

    func testPasswordRecoveryValidationAndResendCooldown() async {
        let authService = MockAuthService()
        authService.forgotPasswordResult = .success("Instructions sent.")
        authService.resetPasswordResult = .success("Password updated.")

        let vm = PasswordRecoveryViewModel(authService: authService, initialEmail: "alex@dailymood.app")
        let t0 = Date(timeIntervalSince1970: 1_000_000)

        let firstRequest = await vm.requestResetEmail(at: t0)
        XCTAssertTrue(firstRequest)
        XCTAssertEqual(vm.successMessage, "Instructions sent.")

        // Rapid second tap inside 30s cooldown is blocked client-side
        let blockedRequest = await vm.requestResetEmail(at: t0.addingTimeInterval(5))
        XCTAssertFalse(blockedRequest)
        XCTAssertGreaterThan(vm.remainingCooldownSeconds(at: t0.addingTimeInterval(5)), 0)
        XCTAssertNotNil(vm.errorMessage)

        // Reset validation checks token and matching password
        vm.resetToken = "   "
        vm.newPassword = "StrongPassword1"
        vm.confirmPassword = "StrongPassword1"
        let emptyTokenOk = await vm.submitNewPassword()
        XCTAssertFalse(emptyTokenOk)

        vm.resetToken = "reset-token-abc"
        let resetOk = await vm.submitNewPassword()
        XCTAssertTrue(resetOk)
        XCTAssertTrue(vm.didCompleteReset)
        XCTAssertEqual(vm.resetToken, "")
        XCTAssertEqual(vm.newPassword, "")
    }

    func testSuspendedAccountAndAccountSwitchCleanup() async throws {
        let authService = MockAuthService()
        let googleProvider = MockGoogleFirebaseProvider()
        let store = InMemoryAuthSessionStore()
        let bio = MockBiometricAuthenticator()
        let manager = AuthSessionManager(
            authService: authService,
            googleFirebaseProvider: googleProvider,
            sessionStore: store,
            biometricService: bio,
            userDefaults: testDefaults
        )

        // Sign in as User A with Face ID enabled and populate widget snapshot
        let userA = sampleUser(id: "user-a", email: "a@dailymood.app")
        authService.loginResult = .success(AuthSessionResponse(
            accessToken: "jwt-a",
            tokenType: "Bearer",
            expiresAt: Date().addingTimeInterval(3600),
            user: userA,
            refreshToken: "ref-a",
            refreshExpiresAt: Date().addingTimeInterval(86400)
        ))
        try await manager.login(email: userA.email, password: "Password1")
        try await manager.enableFaceIDSessionUnlock()
        XCTAssertTrue(manager.isBiometricSessionEnabled)

        WidgetSnapshotStore.save(WidgetSnapshot(
            latestMoodName: "Calm",
            latestMoodEmoji: "C",
            latestEntryTitle: "Private Note",
            currentStreak: 3,
            totalEntries: 5,
            dailyPromptQuestion: "Prompt",
            hideSensitiveContent: false,
            accentThemeRaw: "sage",
            updatedAt: Date()
        ), reloadTimelines: false)

        // Switching to User B clears previous widget snapshot and biometric binding
        let userB = sampleUser(id: "user-b", email: "b@dailymood.app")
        authService.loginResult = .success(AuthSessionResponse(
            accessToken: "jwt-b",
            tokenType: "Bearer",
            expiresAt: Date().addingTimeInterval(3600),
            user: userB,
            refreshToken: "ref-b",
            refreshExpiresAt: Date().addingTimeInterval(86400)
        ))
        try await manager.login(email: userB.email, password: "Password1")

        XCTAssertEqual(manager.authState, .authenticated(user: userB))
        XCTAssertFalse(manager.isBiometricSessionEnabled)
        XCTAssertFalse(store.hasBiometricProtectedCredential())
        XCTAssertNil(WidgetSnapshotStore.load().latestEntryTitle)

        // Restore launch with 403 accountSuspended clears all credentials immediately
        authService.profileResult = .failure(AuthError.accountSuspended("Account suspended."))
        await manager.restoreSessionOnLaunch()
        XCTAssertEqual(manager.authState, .unauthenticated)
        XCTAssertNil(store.readAccessToken())
        XCTAssertFalse(manager.isOfflineSession)
        WidgetSnapshotStore.save(.empty, reloadTimelines: false)
    }

    func testOfflineLaunchAndFailed401RefreshOfflineDoNotBypassAuth() async throws {
        let authService = MockAuthService()
        let store = InMemoryAuthSessionStore()
        let manager = AuthSessionManager(
            authService: authService,
            googleFirebaseProvider: MockGoogleFirebaseProvider(),
            sessionStore: store,
            biometricService: MockBiometricAuthenticator(),
            userDefaults: testDefaults
        )

        let user = sampleUser(id: "user-off", email: "offline@dailymood.app")
        try store.saveSessionTokens(accessToken: "jwt-1", refreshToken: "ref-1", user: user)

        // Network unavailable with valid cached user marks isOfflineSession = true
        authService.profileResult = .failure(AuthError.networkUnavailable("Offline"))
        await manager.restoreSessionOnLaunch()
        XCTAssertEqual(manager.authState, .authenticated(user: user))
        XCTAssertTrue(manager.isOfflineSession)

        // Subsequent revalidation succeeds when online
        authService.profileResult = .success(user)
        await manager.revalidateOfflineSession()
        XCTAssertFalse(manager.isOfflineSession)

        // Explicit 401 followed by offline refresh must NOT re-enter authenticated state
        authService.profileResult = .failure(AuthError.invalidCredentials("Revoked token"))
        authService.refreshResult = .failure(AuthError.networkUnavailable("Offline"))
        await manager.restoreSessionOnLaunch()
        XCTAssertEqual(manager.authState, .unauthenticated)
        XCTAssertNil(store.readAccessToken())
    }

    func testAppPINProgressiveLockoutAndReset() async throws {
        let pinStore = InMemorySecureCredentialStore()
        let bio = MockBiometricAuthenticator()
        let lockManager = AppLockManager(
            biometricService: bio,
            credentialStore: pinStore,
            userDefaults: testDefaults
        )

        try lockManager.saveAppPIN("2468")
        lockManager.isAppLockEnabled = true
        lockManager.lockApp()
        XCTAssertTrue(lockManager.isLocked)

        // Failed attempts 1 and 2 warn without locking out yet
        let t0 = Date(timeIntervalSince1970: 2_000_000)
        XCTAssertFalse(lockManager.unlockWithAppPIN("0000", at: t0))
        XCTAssertEqual(lockManager.failedPINAttempts, 1)
        XCTAssertFalse(lockManager.isPINLockedOut(at: t0))

        XCTAssertFalse(lockManager.unlockWithAppPIN("0000", at: t0.addingTimeInterval(1)))
        XCTAssertEqual(lockManager.failedPINAttempts, 2)
        XCTAssertFalse(lockManager.isPINLockedOut(at: t0.addingTimeInterval(1)))

        // 3rd wrong attempt enforces progressive lockout
        XCTAssertFalse(lockManager.unlockWithAppPIN("0000", at: t0.addingTimeInterval(2)))
        XCTAssertEqual(lockManager.failedPINAttempts, 3)
        XCTAssertTrue(lockManager.isPINLockedOut(at: t0.addingTimeInterval(2)))
        XCTAssertGreaterThan(lockManager.remainingPINLockoutSeconds(at: t0.addingTimeInterval(2)), 0)

        // Even the real PIN is blocked during cooldown
        XCTAssertFalse(lockManager.unlockWithAppPIN("2468", at: t0.addingTimeInterval(4)))
        XCTAssertTrue(lockManager.isLocked)

        // After lockout elapses, correct PIN unlocks and resets failed counter
        let afterCooldown = t0.addingTimeInterval(20)
        XCTAssertFalse(lockManager.isPINLockedOut(at: afterCooldown))
        XCTAssertTrue(lockManager.unlockWithAppPIN("2468", at: afterCooldown))
        XCTAssertFalse(lockManager.isLocked)
        XCTAssertEqual(lockManager.failedPINAttempts, 0)
        XCTAssertNil(lockManager.pinLockoutUntil)
    }

    func testRemoteJournalRepositoryHandles401Retry403Forbidden429AndValidation() async throws {
        MockURLProtocol.reset()
        defer { MockURLProtocol.reset() }

        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: config)
        let center = NotificationCenter()

        var currentToken: String? = "initial-jwt"
        var refreshCount = 0
        let expiredLock = NSLock()
        var expiredNotificationCount = 0
        let observer = center.addObserver(
            forName: AppConfiguration.authSessionDidExpireNotification,
            object: nil,
            queue: nil
        ) { _ in
            expiredLock.lock()
            expiredNotificationCount += 1
            expiredLock.unlock()
        }
        defer { center.removeObserver(observer) }

        let readExpiredCount = {
            expiredLock.lock()
            defer { expiredLock.unlock() }
            return expiredNotificationCount
        }

        let repo = RemoteJournalRepository(
            baseURL: URL(string: "https://api.example.com/api/entries")!,
            reflectionsBaseURL: URL(string: "https://api.example.com/api/reflections")!,
            session: session,
            notificationCenter: center,
            accessTokenProvider: { currentToken },
            tokenRefreshHandler: {
                refreshCount += 1
                currentToken = "refreshed-jwt"
                return "refreshed-jwt"
            }
        )

        let entryJSON = """
        [
          {
            "id": "entry-1",
            "title": "Evening Check-In",
            "notes": "Calm evening",
            "mood": "Calm",
            "category": "Personal",
            "journalDate": "2026-06-01",
            "createdAt": "2026-06-01T18:00:00Z",
            "updatedAt": "2026-06-01T18:00:00Z",
            "status": "Published",
            "isPinned": false,
            "isFavorite": false,
            "tags": []
          }
        ]
        """.data(using: .utf8)!

        // 1) 401 -> single refresh -> retry 200 succeeds
        MockURLProtocol.enqueue { request in
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer initial-jwt")
            let res = HTTPURLResponse(url: request.url!, statusCode: 401, httpVersion: nil, headerFields: nil)!
            return (res, Data(#"{"message":"Token expired"}"#.utf8))
        }
        MockURLProtocol.enqueue { request in
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer refreshed-jwt")
            let res = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (res, entryJSON)
        }

        let entries = try await repo.fetchEntries()
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(refreshCount, 1)
        XCTAssertEqual(readExpiredCount(), 0)

        // 2) 403 Forbidden -> throws .forbidden without triggering refresh or expiry
        MockURLProtocol.enqueue { request in
            let res = HTTPURLResponse(url: request.url!, statusCode: 403, httpVersion: nil, headerFields: nil)!
            return (res, Data(#"{"message":"Access denied"}"#.utf8))
        }
        do {
            _ = try await repo.fetchEntry(id: "other-users-entry")
            XCTFail("Expected forbidden error")
        } catch let error as APIError {
            XCTAssertEqual(error, .forbidden("Access denied"))
        }
        XCTAssertEqual(refreshCount, 1)
        XCTAssertEqual(readExpiredCount(), 0)

        // 3) 401 followed by second 401 after refresh -> triggers authSessionDidExpireNotification
        MockURLProtocol.enqueue { request in
            let res = HTTPURLResponse(url: request.url!, statusCode: 401, httpVersion: nil, headerFields: nil)!
            return (res, Data(#"{"message":"Token expired"}"#.utf8))
        }
        MockURLProtocol.enqueue { request in
            let res = HTTPURLResponse(url: request.url!, statusCode: 401, httpVersion: nil, headerFields: nil)!
            return (res, Data(#"{"message":"Token revoked"}"#.utf8))
        }
        do {
            _ = try await repo.fetchEntry(id: "entry-1")
            XCTFail("Expected unauthorized error")
        } catch let error as APIError {
            XCTAssertEqual(error, .unauthorized("Token revoked"))
        }
        XCTAssertEqual(refreshCount, 2)
        XCTAssertEqual(readExpiredCount(), 1)

        // 4) 429 Rate limit -> throws .rateLimited
        MockURLProtocol.enqueue { request in
            let res = HTTPURLResponse(url: request.url!, statusCode: 429, httpVersion: nil, headerFields: nil)!
            return (res, Data(#"{"message":"Slow down"}"#.utf8))
        }
        do {
            _ = try await repo.fetchReflections()
            XCTFail("Expected rateLimited error")
        } catch let error as APIError {
            XCTAssertEqual(error, .rateLimited("Slow down"))
        }

        // 5) Path traversal ID rejected before network call
        let recordedBefore = MockURLProtocol.recordedRequests.count
        do {
            _ = try await repo.fetchEntry(id: "../admin")
            XCTFail("Expected validation error")
        } catch let error as APIError {
            XCTAssertEqual(error, .validation("Invalid item identifier."))
        }
        XCTAssertEqual(MockURLProtocol.recordedRequests.count, recordedBefore)

        // 6) Offline URLError maps cleanly to .offline
        MockURLProtocol.enqueue { _ in
            throw URLError(.notConnectedToInternet)
        }
        do {
            _ = try await repo.fetchReflections()
            XCTFail("Expected offline error")
        } catch let error as APIError {
            if case .offline = error {
                // expected
            } else {
                XCTFail("Expected .offline error, got \(error)")
            }
        }
    }
}

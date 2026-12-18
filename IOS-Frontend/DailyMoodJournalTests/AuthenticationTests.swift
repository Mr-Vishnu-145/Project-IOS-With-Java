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
}

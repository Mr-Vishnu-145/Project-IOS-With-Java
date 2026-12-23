import FirebaseCore
import GoogleSignIn
import SwiftUI
import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        if FirebaseApp.app() == nil {
            FirebaseApp.configure()
        }
        return true
    }

    func application(
        _ app: UIApplication,
        open url: URL,
        options: [UIApplication.OpenURLOptionsKey: Any] = [:]
    ) -> Bool {
        GIDSignIn.sharedInstance.handle(url)
    }

    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        .portrait
    }
}

/// SwiftUI iOS client entry point connected to the Java Spring Boot + PostgreSQL backend.
@main
struct DailyMoodJournalApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase

    @AppStorage(AppConfiguration.StorageKeys.privacyPreviewEnabled)
    private var privacyPreviewEnabled: Bool = true

    @State private var authSessionManager: AuthSessionManager
    @State private var repository: RemoteJournalRepository
    @State private var aiChatService: RemoteAIChatService
    @State private var aiMemoryService: RemoteAIMemoryService
    @State private var appLockManager = AppLockManager()
    @State private var themeManager = ThemeManager()
    @State private var reminderManager = ReminderManager()
    @State private var hasStartedLaunchSequence = false

    private let authService: any AuthServicing = RemoteAuthService()

    init() {
        let sessionManager = AuthSessionManager()
        _authSessionManager = State(initialValue: sessionManager)
        _repository = State(initialValue: RemoteJournalRepository(
            accessTokenProvider: { sessionManager.activeAccessToken },
            tokenRefreshHandler: { try await sessionManager.refreshAccessTokenForAPI() }
        ))
        let aiClient = AuthenticatedAIHTTPClient(
            accessTokenProvider: { sessionManager.activeAccessToken },
            tokenRefreshHandler: { try await sessionManager.refreshAccessTokenForAPI() }
        )
        _aiChatService = State(initialValue: RemoteAIChatService(httpClient: aiClient))
        _aiMemoryService = State(initialValue: RemoteAIMemoryService(httpClient: aiClient))
    }

    private var shouldObscurePreview: Bool {
        privacyPreviewEnabled && scenePhase != .active && !appLockManager.isShowingLaunchSplash
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                Group {
                    if appLockManager.isShowingLaunchSplash {
                        LaunchSplashView()
                    } else {
                        switch authSessionManager.authState {
                        case .restoring:
                            LaunchSplashView()

                        case .unauthenticated:
                            WelcomeAuthView(
                                authSessionManager: authSessionManager,
                                authService: authService
                            )

                        case .biometricLocked(let lockedUser):
                            BiometricSessionUnlockView(
                                user: lockedUser,
                                authSessionManager: authSessionManager
                            )

                        case .authenticated(let activeUser):
                            if appLockManager.isLocked {
                                AppLockView(
                                    viewModel: AppLockViewModel(
                                        appLockManager: appLockManager,
                                        onSignOut: {
                                            Task {
                                                await authSessionManager.logout()
                                            }
                                        }
                                    )
                                )
                            } else {
                                RootTabView(
                                    repository: repository,
                                    appLockManager: appLockManager,
                                    reminderManager: reminderManager,
                                    authSessionManager: authSessionManager
                                )
                                .environment(\.aiChatService, aiChatService)
                                .environment(\.aiMemoryService, aiMemoryService)
                                .id(activeUser.id)
                            }
                        }
                    }
                }
                .environment(themeManager)
                .tint(themeManager.accentColor)
                .preferredColorScheme(themeManager.appearancePreference.colorScheme)
                .modifier(OptionalDynamicTypeModifier(size: themeManager.textSizePreference.dynamicTypeSize))

                if shouldObscurePreview {
                    privacySwitcherCover
                }
            }
            .onOpenURL { url in
                GIDSignIn.sharedInstance.handle(url)
            }
            .task {
                guard !hasStartedLaunchSequence else { return }
                hasStartedLaunchSequence = true
                async let splashDelay: Void = appLockManager.completeLaunchSplash(autoPromptBiometrics: false)
                await authSessionManager.restoreSessionOnLaunch()
                _ = await splashDelay

                if case .authenticated = authSessionManager.authState,
                   appLockManager.isAppLockEnabled,
                   appLockManager.isLocked,
                   appLockManager.isBiometricUnlockEnabled,
                   appLockManager.biometricAvailability.isAvailable {
                    await appLockManager.unlockWithBiometrics()
                }
            }
            .sheet(isPresented: Binding(
                get: { authSessionManager.shouldOfferFaceIDSetup },
                set: { presented in
                    if !presented {
                        authSessionManager.dismissFaceIDOptInPrompt()
                    }
                }
            )) {
                FaceIDSetupPromptSheet(authSessionManager: authSessionManager)
                    .environment(themeManager)
            }
            .onChange(of: scenePhase) { _, newPhase in
                switch newPhase {
                case .background:
                    appLockManager.handleSceneDidEnterBackground()
                    authSessionManager.handleSceneDidEnterBackground(lockBehavior: appLockManager.lockBehavior)
                case .active:
                    appLockManager.handleSceneDidBecomeActive()
                    authSessionManager.handleSceneDidBecomeActive(lockBehavior: appLockManager.lockBehavior)
                default:
                    break
                }
            }
        }
    }

    private var privacySwitcherCover: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .ignoresSafeArea()
            VStack(spacing: 12) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(themeManager.accentColor)
                Text("Daily Mood Journal")
                    .font(.headline)
                Text("Content hidden while inactive")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct OptionalDynamicTypeModifier: ViewModifier {
    let size: DynamicTypeSize?

    func body(content: Content) -> some View {
        if let size {
            content.dynamicTypeSize(size)
        } else {
            content
        }
    }
}

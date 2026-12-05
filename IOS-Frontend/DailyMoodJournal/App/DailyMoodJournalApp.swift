import SwiftUI
import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {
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

    @State private var repository = RemoteJournalRepository()
    @State private var appLockManager = AppLockManager()
    @State private var themeManager = ThemeManager()
    @State private var reminderManager = ReminderManager()

    private var shouldObscurePreview: Bool {
        privacyPreviewEnabled && scenePhase != .active && !appLockManager.isShowingLaunchSplash
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                Group {
                    if appLockManager.isShowingLaunchSplash {
                        LaunchSplashView()
                            .task {
                                await appLockManager.completeLaunchSplash()
                            }
                    } else if appLockManager.isLocked {
                        AppLockView(
                            viewModel: AppLockViewModel(appLockManager: appLockManager)
                        )
                    } else {
                        RootTabView(
                            repository: repository,
                            appLockManager: appLockManager,
                            reminderManager: reminderManager
                        )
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
            .onChange(of: scenePhase) { _, newPhase in
                switch newPhase {
                case .background:
                    appLockManager.handleSceneDidEnterBackground()
                case .active:
                    appLockManager.handleSceneDidBecomeActive()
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

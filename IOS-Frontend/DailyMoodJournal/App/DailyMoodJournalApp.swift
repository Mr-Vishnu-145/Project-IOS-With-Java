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

/// SwiftUI iOS client entry point connected to the Java Spring Boot + MySQL backend.
@main
struct DailyMoodJournalApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase

    @AppStorage(AppConfiguration.StorageKeys.appearancePreference)
    private var appearanceRawValue: String = AppearancePreference.system.rawValue

    @State private var repository = RemoteJournalRepository()
    @State private var appLockManager = AppLockManager()

    private var preferredScheme: ColorScheme? {
        (AppearancePreference(rawValue: appearanceRawValue) ?? .system).colorScheme
    }

    var body: some Scene {
        WindowGroup {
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
                        appLockManager: appLockManager
                    )
                }
            }
            .preferredColorScheme(preferredScheme)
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
}

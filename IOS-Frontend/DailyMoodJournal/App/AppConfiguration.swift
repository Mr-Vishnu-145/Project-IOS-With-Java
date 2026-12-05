import Foundation
import SwiftUI

enum AppConfiguration {
    static let appName = "Daily Mood & Journal Reflection Log"
    static let shortName = "Daily Mood Journal"
    static let bundleIdentifier = "com.dailymoodjournal.javaclient"

    /// Base URL for the hosted Java Spring Boot + PostgreSQL REST API on Render.
    static let apiBaseURL = URL(string: "https://project-ios-with-java.onrender.com/api/entries")!

    static let maxTitleLength = 120
    static let maxNotesLength = 5000
    static let minPINLength = 4
    static let maxPINLength = 6
    static let dashboardRecentLimit = 5

    enum StorageKeys {
        static let appearancePreference = "dmj.settings.appearance"
        static let appLockEnabled = "dmj.security.appLockEnabled"
        static let biometricUnlockEnabled = "dmj.security.biometricUnlockEnabled"
        static let lockBehavior = "dmj.security.lockBehavior"
        static let lastBackgroundTimestamp = "dmj.security.lastBackgroundTimestamp"
    }

    enum Keychain {
        static let service = "com.dailymoodjournal.javaclient.keychain"
        static let pinHashAccount = "app_pin_hash_v1"
        static let pinSaltAccount = "app_pin_salt_v1"
    }

    static let journalDataDidChangeNotification = Notification.Name("dmj.java.journalDataDidChange")
}

enum AppearancePreference: String, CaseIterable, Identifiable, Sendable {
    case system, light, dark
    var id: String { rawValue }
    var displayName: String { rawValue.capitalized }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

enum AppLockBehavior: String, CaseIterable, Identifiable, Sendable {
    case immediate, afterOneMinute, onLaunchOnly
    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .immediate: return "Immediately"
        case .afterOneMinute: return "After 1 Minute"
        case .onLaunchOnly: return "On App Launch Only"
        }
    }
    var descriptionText: String {
        switch self {
        case .immediate: return "Locks as soon as the app leaves the screen."
        case .afterOneMinute: return "Locks if the app stays in the background for more than 60 seconds."
        case .onLaunchOnly: return "Locks only when the app is freshly launched."
        }
    }
    var gracePeriodSeconds: TimeInterval? {
        switch self {
        case .immediate: return 0
        case .afterOneMinute: return 60
        case .onLaunchOnly: return nil
        }
    }
}

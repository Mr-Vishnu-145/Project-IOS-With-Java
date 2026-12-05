import Foundation
import SwiftUI

enum AppConfiguration {
    static let appName = "Daily Mood & Journal Reflection Log"
    static let shortName = "Daily Mood Journal"
    static let bundleIdentifier = "com.dailymoodjournal.javaclient"

    /// Base URL for the hosted Java Spring Boot + PostgreSQL REST API on Render.
    static let apiBaseURL = URL(string: "https://project-ios-with-java.onrender.com/api/entries")!

    /// Base URL for reflection prompt responses derived from `apiBaseURL`.
    static var reflectionsBaseURL: URL {
        apiBaseURL.deletingLastPathComponent().appendingPathComponent("reflections")
    }

    enum AppGroup {
        static let suiteName = "group.com.dailymoodjournal.javaclient.shared"
        static let widgetSnapshotKey = "dmj.widget.snapshot.v1"
    }

    static let maxTitleLength = 120
    static let maxNotesLength = 5000
    static let maxPromptResponseLength = 5000
    static let minPINLength = 4
    static let maxPINLength = 6
    static let dashboardRecentLimit = 5
    static let defaultWeeklyGoal = 5

    enum StorageKeys {
        static let appearancePreference = "dmj.settings.appearance"
        static let accentTheme = "dmj.personalization.accentTheme"
        static let textSizePreference = "dmj.personalization.textSize"
        static let reduceMotionOverride = "dmj.personalization.reduceMotion"
        static let selectedAppIcon = "dmj.personalization.appIcon"

        static let appLockEnabled = "dmj.security.appLockEnabled"
        static let biometricUnlockEnabled = "dmj.security.biometricUnlockEnabled"
        static let lockBehavior = "dmj.security.lockBehavior"
        static let lastBackgroundTimestamp = "dmj.security.lastBackgroundTimestamp"
        static let privacyPreviewEnabled = "dmj.security.privacyPreviewEnabled"
        static let confirmBeforeDelete = "dmj.security.confirmBeforeDelete"

        static let weeklyGoalTarget = "dmj.goals.weeklyTarget"
        static let memoryRemindersEnabled = "dmj.memories.remindersEnabled"
        static let hideSensitiveWidgetContent = "dmj.widgets.hideSensitive"
        static let selectedWidgetPreviewStyle = "dmj.widgets.previewStyle"

        static let reminderEnabled = "dmj.reminders.enabled"
        static let reminderHour = "dmj.reminders.hour"
        static let reminderMinute = "dmj.reminders.minute"
        static let reminderWeekdays = "dmj.reminders.weekdays"
        static let reminderQuietHoursEnabled = "dmj.reminders.quietHoursEnabled"
        static let reminderQuietStartMinutes = "dmj.reminders.quietStartMinutes"
        static let reminderQuietEndMinutes = "dmj.reminders.quietEndMinutes"
        static let reminderMessage = "dmj.reminders.message"
    }

    enum Keychain {
        static let service = "com.dailymoodjournal.javaclient.keychain"
        static let pinHashAccount = "app_pin_hash_v1"
        static let pinSaltAccount = "app_pin_salt_v1"
    }

    static let journalDataDidChangeNotification = Notification.Name("dmj.java.journalDataDidChange")
    static let reflectionDataDidChangeNotification = Notification.Name("dmj.java.reflectionDataDidChange")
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

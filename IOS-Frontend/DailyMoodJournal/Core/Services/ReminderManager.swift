import Foundation
import Observation
import UserNotifications

enum ReminderAuthorizationState: Equatable, Sendable {
    case notDetermined
    case authorized
    case denied
    case provisional

    var displayText: String {
        switch self {
        case .notDetermined: return "Permission Not Requested"
        case .authorized: return "Allowed"
        case .denied: return "Denied in iOS Settings"
        case .provisional: return "Provisional"
        }
    }
}

protocol NotificationCenterScheduling: Sendable {
    func currentAuthorizationState() async -> ReminderAuthorizationState
    func requestAuthorization() async throws -> Bool
    func schedule(_ request: UNNotificationRequest) async throws
    func removePendingRequests(withIdentifiers identifiers: [String])
}

final class SystemNotificationScheduler: NotificationCenterScheduling, @unchecked Sendable {
    private let center: UNUserNotificationCenter

    init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    func currentAuthorizationState() async -> ReminderAuthorizationState {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined: return .notDetermined
        case .authorized, .ephemeral: return .authorized
        case .provisional: return .provisional
        case .denied: return .denied
        @unknown default: return .notDetermined
        }
    }

    func requestAuthorization() async throws -> Bool {
        try await center.requestAuthorization(options: [.alert, .sound, .badge])
    }

    func schedule(_ request: UNNotificationRequest) async throws {
        try await center.add(request)
    }

    func removePendingRequests(withIdentifiers identifiers: [String]) {
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
    }
}

@MainActor
@Observable
final class ReminderManager {
    static let defaultMessage = "Take a quiet moment to log your mood and today's reflection."
    static let weekdayPrefix = "dmj.daily.reminder.weekday."

    var isEnabled: Bool {
        didSet { userDefaults.set(isEnabled, forKey: AppConfiguration.StorageKeys.reminderEnabled) }
    }
    var reminderTime: Date {
        didSet {
            let comps = calendar.dateComponents([.hour, .minute], from: reminderTime)
            userDefaults.set(comps.hour ?? 20, forKey: AppConfiguration.StorageKeys.reminderHour)
            userDefaults.set(comps.minute ?? 30, forKey: AppConfiguration.StorageKeys.reminderMinute)
        }
    }
    /// Calendar weekday integers (`1` = Sunday ... `7` = Saturday).
    var selectedWeekdays: Set<Int> {
        didSet { userDefaults.set(Array(selectedWeekdays).sorted(), forKey: AppConfiguration.StorageKeys.reminderWeekdays) }
    }
    var quietHoursEnabled: Bool {
        didSet { userDefaults.set(quietHoursEnabled, forKey: AppConfiguration.StorageKeys.reminderQuietHoursEnabled) }
    }
    var quietStartTime: Date {
        didSet {
            userDefaults.set(minutesFromMidnight(quietStartTime), forKey: AppConfiguration.StorageKeys.reminderQuietStartMinutes)
        }
    }
    var quietEndTime: Date {
        didSet {
            userDefaults.set(minutesFromMidnight(quietEndTime), forKey: AppConfiguration.StorageKeys.reminderQuietEndMinutes)
        }
    }
    var customMessage: String {
        didSet { userDefaults.set(customMessage, forKey: AppConfiguration.StorageKeys.reminderMessage) }
    }

    private(set) var authorizationState: ReminderAuthorizationState = .notDetermined
    private(set) var statusMessage: String?
    private(set) var errorMessage: String?
    private(set) var isSaving: Bool = false

    private let scheduler: any NotificationCenterScheduling
    private let userDefaults: UserDefaults
    private let calendar: Calendar

    init(
        scheduler: any NotificationCenterScheduling = SystemNotificationScheduler(),
        userDefaults: UserDefaults = .standard,
        calendar: Calendar = .current
    ) {
        self.scheduler = scheduler
        self.userDefaults = userDefaults
        self.calendar = calendar

        self.isEnabled = userDefaults.bool(forKey: AppConfiguration.StorageKeys.reminderEnabled)

        let hour = userDefaults.object(forKey: AppConfiguration.StorageKeys.reminderHour) as? Int ?? 20
        let minute = userDefaults.object(forKey: AppConfiguration.StorageKeys.reminderMinute) as? Int ?? 30
        self.reminderTime = calendar.date(from: DateComponents(hour: hour, minute: minute)) ?? Date()

        if let savedDays = userDefaults.array(forKey: AppConfiguration.StorageKeys.reminderWeekdays) as? [Int],
           !savedDays.isEmpty {
            self.selectedWeekdays = Set(savedDays.filter { (1...7).contains($0) })
        } else {
            self.selectedWeekdays = Set(1...7)
        }

        if userDefaults.object(forKey: AppConfiguration.StorageKeys.reminderQuietHoursEnabled) == nil {
            self.quietHoursEnabled = true
        } else {
            self.quietHoursEnabled = userDefaults.bool(forKey: AppConfiguration.StorageKeys.reminderQuietHoursEnabled)
        }

        let startMin = userDefaults.object(forKey: AppConfiguration.StorageKeys.reminderQuietStartMinutes) as? Int ?? (22 * 60 + 30)
        let endMin = userDefaults.object(forKey: AppConfiguration.StorageKeys.reminderQuietEndMinutes) as? Int ?? (7 * 60 + 30)
        self.quietStartTime = calendar.date(from: DateComponents(hour: startMin / 60, minute: startMin % 60)) ?? Date()
        self.quietEndTime = calendar.date(from: DateComponents(hour: endMin / 60, minute: endMin % 60)) ?? Date()

        self.customMessage = userDefaults.string(forKey: AppConfiguration.StorageKeys.reminderMessage) ?? Self.defaultMessage
    }

    static func identifier(forWeekday weekday: Int) -> String {
        "\(weekdayPrefix)\(weekday)"
    }

    static var allWeekdayIdentifiers: [String] {
        (1...7).map { identifier(forWeekday: $0) }
    }

    var isSelectedTimeInsideQuietHours: Bool {
        guard quietHoursEnabled else { return false }
        return Self.isTimeInQuietHours(
            minutesOfDay: minutesFromMidnight(reminderTime),
            quietStartMinutes: minutesFromMidnight(quietStartTime),
            quietEndMinutes: minutesFromMidnight(quietEndTime)
        )
    }

    static func isTimeInQuietHours(
        minutesOfDay: Int,
        quietStartMinutes: Int,
        quietEndMinutes: Int
    ) -> Bool {
        if quietStartMinutes == quietEndMinutes {
            return false
        }
        if quietStartMinutes < quietEndMinutes {
            return minutesOfDay >= quietStartMinutes && minutesOfDay < quietEndMinutes
        } else {
            // Overnight quiet hours (e.g., 22:30 -> 07:30)
            return minutesOfDay >= quietStartMinutes || minutesOfDay < quietEndMinutes
        }
    }

    func refreshAuthorizationStatus() async {
        authorizationState = await scheduler.currentAuthorizationState()
    }

    func saveAndApplySchedule() async {
        isSaving = true
        statusMessage = nil
        errorMessage = nil
        defer { isSaving = false }

        // Always clear old reminder requests first to prevent duplicates.
        scheduler.removePendingRequests(withIdentifiers: Self.allWeekdayIdentifiers)

        guard isEnabled else {
            statusMessage = "Daily reminders disabled and pending requests cancelled."
            return
        }

        guard !selectedWeekdays.isEmpty else {
            errorMessage = "Select at least one day of the week for your reminder."
            return
        }

        guard !isSelectedTimeInsideQuietHours else {
            errorMessage = "Reminder time falls within Quiet Hours. Adjust the reminder time or Quiet Hours."
            return
        }

        await refreshAuthorizationStatus()
        if authorizationState == .notDetermined {
            do {
                let granted = try await scheduler.requestAuthorization()
                await refreshAuthorizationStatus()
                if !granted {
                    isEnabled = false
                    errorMessage = "Notification permission was declined. You can enable it in iOS Settings."
                    return
                }
            } catch {
                errorMessage = error.localizedDescription
                return
            }
        } else if authorizationState == .denied {
            isEnabled = false
            errorMessage = "Notifications are disabled in iOS Settings. Enable them there to schedule reminders."
            return
        }

        let bodyText = customMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? Self.defaultMessage
            : customMessage.trimmingCharacters(in: .whitespacesAndNewlines)

        let comps = calendar.dateComponents([.hour, .minute], from: reminderTime)
        let hour = comps.hour ?? 20
        let minute = comps.minute ?? 30

        do {
            for weekday in selectedWeekdays.sorted() {
                let content = UNMutableNotificationContent()
                content.title = "Daily Mood Journal"
                content.body = bodyText
                content.sound = .default

                var dateComponents = DateComponents()
                dateComponents.weekday = weekday
                dateComponents.hour = hour
                dateComponents.minute = minute

                let trigger = UNCalendarNotificationTrigger(dateMatching: dateComponents, repeats: true)
                let request = UNNotificationRequest(
                    identifier: Self.identifier(forWeekday: weekday),
                    content: content,
                    trigger: trigger
                )
                try await scheduler.schedule(request)
            }
            statusMessage = "Scheduled for \(selectedWeekdays.count) \(selectedWeekdays.count == 1 ? "day" : "days") at \(reminderTime.formatted(date: .omitted, time: .shortened))."
        } catch {
            errorMessage = "Could not schedule reminders: \(error.localizedDescription)"
        }
    }

    private func minutesFromMidnight(_ date: Date) -> Int {
        let comps = calendar.dateComponents([.hour, .minute], from: date)
        return (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
    }
}

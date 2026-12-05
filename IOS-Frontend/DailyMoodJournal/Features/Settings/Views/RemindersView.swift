import SwiftUI
import UIKit

struct RemindersView: View {
    @State var manager: ReminderManager
    @Environment(\.openURL) private var openURL

    private let weekdayItems: [(id: Int, label: String)] = [
        (1, "Sun"), (2, "Mon"), (3, "Tue"), (4, "Wed"),
        (5, "Thu"), (6, "Fri"), (7, "Sat")
    ]

    var body: some View {
        Form {
            notificationPreviewSection
            permissionSection
            scheduleSection
            quietHoursSection
            messageSection
            actionSection
        }
        .navigationTitle("Smart Reminders")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await manager.refreshAuthorizationStatus()
        }
    }

    private var notificationPreviewSection: some View {
        Section("Notification Preview") {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label("Daily Mood Journal", systemImage: "book.pages.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.accent)
                    Spacer()
                    Text(manager.reminderTime.formatted(date: .omitted, time: .shortened))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Text(manager.customMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                     ? ReminderManager.defaultMessage
                     : manager.customMessage)
                    .font(.subheadline)
            }
            .padding(.vertical, 4)
        }
    }

    private var permissionSection: some View {
        Section {
            HStack {
                Text("Permission Status")
                Spacer()
                Text(manager.authorizationState.displayText)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(manager.authorizationState == .denied ? .red : .secondary)
            }

            if manager.authorizationState == .denied {
                Button("Open iOS Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                }
            }
        } footer: {
            Text("Reminders are scheduled locally on your iPhone using UserNotifications. We only request notification permission when you enable reminders.")
        }
    }

    private var scheduleSection: some View {
        Section("Schedule") {
            Toggle("Enable Daily Reminder", isOn: $manager.isEnabled)
                .tint(AppTheme.accent)

            DatePicker("Reminder Time", selection: $manager.reminderTime, displayedComponents: [.hourAndMinute])
                .tint(AppTheme.accent)

            VStack(alignment: .leading, spacing: 8) {
                Text("Repeat Days").font(.subheadline)
                HStack(spacing: 6) {
                    ForEach(weekdayItems, id: \.id) { item in
                        let selected = manager.selectedWeekdays.contains(item.id)
                        Button {
                            if selected {
                                manager.selectedWeekdays.remove(item.id)
                            } else {
                                manager.selectedWeekdays.insert(item.id)
                            }
                        } label: {
                            Text(item.label)
                                .font(.caption2.weight(.bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(selected ? AppTheme.accent : AppTheme.screenBackground)
                                .foregroundStyle(selected ? .white : .primary)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var quietHoursSection: some View {
        Section {
            Toggle("Respect Quiet Hours", isOn: $manager.quietHoursEnabled)
                .tint(AppTheme.accent)

            if manager.quietHoursEnabled {
                DatePicker("Quiet Start", selection: $manager.quietStartTime, displayedComponents: [.hourAndMinute])
                DatePicker("Quiet End", selection: $manager.quietEndTime, displayedComponents: [.hourAndMinute])

                if manager.isSelectedTimeInsideQuietHours {
                    Label("Your selected reminder time falls inside Quiet Hours.", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
        } header: {
            Text("Quiet Hours")
        }
    }

    private var messageSection: some View {
        Section {
            TextField("Reminder message", text: $manager.customMessage, axis: .vertical)
                .lineLimit(2...4)
        } header: {
            Text("Reminder Message")
        } footer: {
            Text("Keep reminder messages general so private journal details do not appear on your Lock Screen.")
        }
    }

    private var actionSection: some View {
        Section {
            Button {
                Task { await manager.saveAndApplySchedule() }
            } label: {
                HStack {
                    Text(manager.isEnabled ? "Save & Schedule Reminders" : "Save & Cancel Pending Reminders")
                        .fontWeight(.semibold)
                    Spacer()
                    if manager.isSaving { ProgressView() }
                }
            }
            .disabled(manager.isSaving)

            if let status = manager.statusMessage {
                Label(status, systemImage: "checkmark.circle.fill")
                    .font(.footnote)
                    .foregroundStyle(AppTheme.accent)
            }
            if let error = manager.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
    }
}

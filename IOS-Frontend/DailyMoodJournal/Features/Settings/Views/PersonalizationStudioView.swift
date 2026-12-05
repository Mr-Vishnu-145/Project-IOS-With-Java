import SwiftUI
import UIKit

struct PersonalizationStudioView: View {
    @Environment(ThemeManager.self) private var themeManager
    let reminderManager: ReminderManager

    @State private var showingResetConfirmation = false
    @State private var iconStatusMessage: String?
    @State private var iconErrorMessage: String?

    var body: some View {
        @Bindable var theme = themeManager

        Form {
            accentThemeSection(theme: $theme)
            appearanceSection(theme: $theme)
            typographySection(theme: $theme)
            motionAndNotificationsSection(theme: $theme)
            appIconSection(theme: $theme)
            resetSection
        }
        .navigationTitle("Personalization Studio")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(
            "Reset Personalization to Defaults?",
            isPresented: $showingResetConfirmation,
            titleVisibility: .visible
        ) {
            Button("Reset to Defaults", role: .destructive) {
                themeManager.resetToDefaults()
                iconStatusMessage = "Appearance preferences restored to defaults."
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func accentThemeSection(theme: Bindable<ThemeManager>) -> some View {
        Section {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 10)], spacing: 10) {
                ForEach(AppAccentTheme.allCases) { option in
                    let isSelected = themeManager.accentTheme == option
                    Button {
                        themeManager.accentTheme = option
                    } label: {
                        VStack(spacing: 6) {
                            Circle()
                                .fill(
                                    LinearGradient(
                                        colors: [option.primaryColor, option.secondaryGradientColor],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(width: 34, height: 34)
                                .overlay(
                                    Circle().stroke(Color.primary, lineWidth: isSelected ? 2.5 : 0)
                                )
                            Text(option.displayName)
                                .font(.caption.weight(isSelected ? .bold : .medium))
                                .foregroundStyle(isSelected ? option.primaryColor : .primary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(isSelected ? option.primaryColor.opacity(0.12) : AppTheme.screenBackground)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(option.displayName) theme\(isSelected ? ", selected" : "")")
                }
            }
            .padding(.vertical, 4)
        } header: {
            Text("Accent Theme")
        } footer: {
            Text("Applies across Dashboard, Journal, Calendar, Calm Corner, and Settings.")
        }
    }

    private func appearanceSection(theme: Bindable<ThemeManager>) -> some View {
        Section("Appearance") {
            Picker("Mode", selection: theme.appearancePreference) {
                ForEach(AppearancePreference.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    private func typographySection(theme: Bindable<ThemeManager>) -> some View {
        Section {
            Picker("Text Size", selection: theme.textSizePreference) {
                ForEach(AppTextSizePreference.allCases) { size in
                    Text(size.displayName).tag(size)
                }
            }
            .pickerStyle(.segmented)

            VStack(alignment: .leading, spacing: 4) {
                Text("Typography Preview")
                    .font(.headline)
                Text("Your reflections remain calm, legible, and aligned with iOS Dynamic Type.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        } header: {
            Text("Text Size")
        }
    }

    private func motionAndNotificationsSection(theme: Bindable<ThemeManager>) -> some View {
        Section("Comfort & Reminders") {
            Toggle("Prefer Reduced Motion", isOn: theme.reduceMotionOverride)
                .tint(themeManager.accentColor)

            NavigationLink {
                RemindersView(manager: reminderManager)
            } label: {
                HStack {
                    Label("Notification Preferences", systemImage: "bell.badge")
                    Spacer()
                    Text(reminderManager.isEnabled ? "On" : "Off")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func appIconSection(theme: Bindable<ThemeManager>) -> some View {
        Section {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 74), spacing: 10)], spacing: 10) {
                ForEach(AppIconChoice.allCases) { choice in
                    let isSelected = themeManager.selectedAppIcon == choice
                    Button {
                        applyAlternateIcon(choice)
                    } label: {
                        VStack(spacing: 6) {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(LinearGradient(colors: choice.previewColors, startPoint: .topLeading, endPoint: .bottomTrailing))
                                .frame(width: 44, height: 44)
                                .overlay(
                                    Image(systemName: "book.pages.fill")
                                        .foregroundStyle(.white)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(themeManager.accentColor, lineWidth: isSelected ? 2 : 0)
                                )
                            Text(choice.displayName)
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.primary)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 4)

            if let iconStatusMessage {
                Text(iconStatusMessage)
                    .font(.caption)
                    .foregroundStyle(themeManager.accentColor)
            }
            if let iconErrorMessage {
                Text(iconErrorMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("App Icon")
        } footer: {
            Text("Alternate runtime icon switching requires matching CFBundleAlternateIcons entries in Info.plist.")
        }
    }

    private var resetSection: some View {
        Section {
            Button("Reset to Defaults", role: .destructive) {
                showingResetConfirmation = true
            }
        }
    }

    private func applyAlternateIcon(_ choice: AppIconChoice) {
        iconStatusMessage = nil
        iconErrorMessage = nil

        guard UIApplication.shared.supportsAlternateIcons else {
            iconErrorMessage = "This device configuration does not support alternate app icons."
            return
        }

        UIApplication.shared.setAlternateIconName(choice.alternateIconName) { error in
            Task { @MainActor in
                if let error {
                    iconErrorMessage = "Could not switch app icon (\(error.localizedDescription)). Ensure alternate icon assets are configured in Info.plist."
                } else {
                    themeManager.selectedAppIcon = choice
                    iconStatusMessage = "App icon updated to \(choice.displayName)."
                }
            }
        }
    }
}

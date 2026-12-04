import SwiftUI

struct SettingsView: View {
    @State var viewModel: SettingsViewModel
    @AppStorage(AppConfiguration.StorageKeys.appearancePreference)
    private var appearanceRawValue: String = AppearancePreference.system.rawValue

    @State private var showingPINSetupSheet = false
    @State private var showingClearDataDialog = false
    @State private var showingSecurityAlert = false
    @State private var securityAlertMessage = ""

    private var appearanceSelection: Binding<AppearancePreference> {
        Binding(
            get: { AppearancePreference(rawValue: appearanceRawValue) ?? .system },
            set: { appearanceRawValue = $0.rawValue }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                if let statusMessage = viewModel.statusMessage {
                    Section {
                        Label(statusMessage, systemImage: "checkmark.circle.fill")
                            .foregroundStyle(AppTheme.accent)
                            .font(.subheadline)
                    }
                }
                if let errorMessage = viewModel.errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                            .font(.subheadline)
                    }
                }

                securitySection
                appearanceSection
                journalDataSection
                aboutSection
            }
            .navigationTitle("Settings")
            .sheet(isPresented: $showingPINSetupSheet) {
                PasscodeSetupSheet { pin in
                    try viewModel.saveAppPIN(pin)
                }
            }
            .confirmationDialog(
                "Clear All Journal Data?",
                isPresented: $showingClearDataDialog,
                titleVisibility: .visible
            ) {
                Button("Delete All \(viewModel.statistics.totalEntries) Entries", role: .destructive) {
                    Task { await viewModel.clearAllJournalData() }
                }
                Button("Cancel", role: .cancel) {}
            }
            .alert("Security Notice", isPresented: $showingSecurityAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(securityAlertMessage)
            }
            .task {
                await viewModel.loadSummary()
            }
            .onDisappear {
                viewModel.clearTransientMessages()
            }
        }
    }

    private var securitySection: some View {
        Section("Security & App Lock") {
            Toggle("Enable App Lock", isOn: Binding(
                get: { viewModel.appLockManager.isAppLockEnabled },
                set: { enabled in
                    if enabled && !viewModel.appLockManager.canEnableAppLock {
                        securityAlertMessage = "Set an App PIN below or enable a device passcode / Face ID in iOS Settings before turning on App Lock."
                        showingSecurityAlert = true
                        return
                    }
                    viewModel.appLockManager.isAppLockEnabled = enabled
                }
            ))
            .tint(AppTheme.accent)

            if viewModel.appLockManager.isAppLockEnabled {
                Toggle(
                    "Unlock with \(viewModel.appLockManager.biometricAvailability.displayName)",
                    isOn: Binding(
                        get: { viewModel.appLockManager.isBiometricUnlockEnabled },
                        set: { viewModel.appLockManager.isBiometricUnlockEnabled = $0 }
                    )
                )
                .disabled(!viewModel.appLockManager.biometricAvailability.isAvailable)
                .tint(AppTheme.accent)

                Picker("Lock Timing", selection: Binding(
                    get: { viewModel.appLockManager.lockBehavior },
                    set: { viewModel.appLockManager.lockBehavior = $0 }
                )) {
                    ForEach(AppLockBehavior.allCases) { behavior in
                        Text(behavior.displayName).tag(behavior)
                    }
                }
            }

            Button { showingPINSetupSheet = true } label: {
                Label(viewModel.appLockManager.hasAppPIN ? "Change App PIN" : "Set App PIN", systemImage: "key.fill")
            }

            if viewModel.appLockManager.hasAppPIN {
                Button("Remove App PIN", role: .destructive) {
                    viewModel.removeAppPIN()
                }
            }
        }
    }

    private var appearanceSection: some View {
        Section("Appearance") {
            Picker("Theme", selection: appearanceSelection) {
                ForEach(AppearancePreference.allCases) { option in
                    Text(option.displayName).tag(option)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    private var journalDataSection: some View {
        Section {
            HStack { Text("Total Entries"); Spacer(); Text("\(viewModel.statistics.totalEntries)").foregroundStyle(.secondary) }
            HStack { Text("Published / Drafts"); Spacer(); Text("\(viewModel.statistics.publishedCount) / \(viewModel.statistics.draftCount)").foregroundStyle(.secondary) }
            HStack { Text("Pinned Entries"); Spacer(); Text("\(viewModel.statistics.pinnedCount)").foregroundStyle(.secondary) }
            Button(role: .destructive) { showingClearDataDialog = true } label: {
                Label("Clear All Journal Data", systemImage: "trash")
            }
            .disabled(viewModel.statistics.totalEntries == 0)
        } header: {
            Text("Journal Data (Java + PostgreSQL)")
        }
    }

    private var aboutSection: some View {
        Section("Privacy & About") {
            NavigationLink { PrivacyInfoView() } label: {
                Label("Privacy & Security Details", systemImage: "hand.raised.fill")
            }
            HStack {
                Text("API Endpoint")
                Spacer()
                Text(AppConfiguration.apiBaseURL.absoluteString)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack {
                Text("Version")
                Spacer()
                Text(viewModel.appVersionString).foregroundStyle(.secondary)
            }
        }
    }
}

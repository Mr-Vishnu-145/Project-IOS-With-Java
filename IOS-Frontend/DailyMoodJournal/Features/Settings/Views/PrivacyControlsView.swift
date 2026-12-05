import SwiftUI
import UIKit

struct PrivacyControlsView: View {
    @State var viewModel: SettingsViewModel
    let repository: any JournalRepository

    @AppStorage(AppConfiguration.StorageKeys.privacyPreviewEnabled)
    private var privacyPreviewEnabled: Bool = true
    @AppStorage(AppConfiguration.StorageKeys.confirmBeforeDelete)
    private var confirmBeforeDelete: Bool = true

    @State private var showingPINSetupSheet = false
    @State private var showingSecurityAlert = false
    @State private var securityAlertMessage = ""

    @State private var exportFormat: ExportFormat = .json
    @State private var includeDraftsInExport: Bool = true
    @State private var showingExportConfirmation = false
    @State private var isExporting = false
    @State private var exportedFileURL: URL?
    @State private var exportErrorMessage: String?

    var body: some View {
        Form {
            securityControlsSection
            privacyBehaviorSection
            exportSection
            storageInfoSection
        }
        .navigationTitle("Privacy & Data")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingPINSetupSheet) {
            PasscodeSetupSheet { pin in
                try viewModel.saveAppPIN(pin)
            }
        }
        .sheet(item: Binding(
            get: { exportedFileURL.map(IdentifiableURL.init) },
            set: { if $0 == nil { exportedFileURL = nil } }
        )) { wrapped in
            ActivityShareView(url: wrapped.url)
        }
        .confirmationDialog(
            "Export Journal Entries?",
            isPresented: $showingExportConfirmation,
            titleVisibility: .visible
        ) {
            Button("Generate \(exportFormat.rawValue) Export") {
                Task { await performExport() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The exported file will contain your journal reflections in plain \(exportFormat.rawValue) format. Share it only with trusted destinations.")
        }
        .alert("Security Notice", isPresented: $showingSecurityAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(securityAlertMessage)
        }
    }

    private var securityControlsSection: some View {
        Section {
            if let authSessionManager = viewModel.authSessionManager {
                Toggle(
                    "Enable \(authSessionManager.biometricAvailability.displayName) Session Unlock",
                    isOn: Binding(
                        get: { authSessionManager.isBiometricSessionEnabled },
                        set: { enabled in
                            Task {
                                await viewModel.toggleFaceIDSessionUnlock(enabled)
                            }
                        }
                    )
                )
                .disabled(!authSessionManager.biometricAvailability.isAvailable)
                .tint(AppTheme.accent)
            }

            Toggle("Enable App Lock", isOn: Binding(
                get: { viewModel.appLockManager.isAppLockEnabled },
                set: { enabled in
                    if enabled && !viewModel.appLockManager.canEnableAppLock {
                        securityAlertMessage = "Set an App PIN below or enable a device passcode / Face ID in iOS Settings first."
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

                Picker("Auto-Lock Timing", selection: Binding(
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

            if viewModel.authSessionManager?.isBiometricSessionEnabled == true || viewModel.appLockManager.isAppLockEnabled {
                Button {
                    viewModel.lockJournalNow()
                } label: {
                    Label("Lock App Now", systemImage: "lock.fill")
                }
            }
        } header: {
            Text("App Lock & Authentication")
        } footer: {
            Text("App Lock protects UI access via Face ID, Touch ID, device passcode, or a Keychain-hashed PIN. It does not encrypt remote database storage.")
        }
    }

    private var privacyBehaviorSection: some View {
        Section {
            Toggle("Blur Preview in App Switcher", isOn: $privacyPreviewEnabled)
                .tint(AppTheme.accent)

            Toggle("Confirm Before Deleting Entries", isOn: $confirmBeforeDelete)
                .tint(AppTheme.accent)
        } header: {
            Text("Privacy & Safety Controls")
        } footer: {
            Text("App Switcher blur covers on-screen content when leaving the foreground, though iOS controls system snapshot behavior.")
        }
    }

    private var exportSection: some View {
        Section {
            Picker("Export Format", selection: $exportFormat) {
                ForEach(ExportFormat.allCases) { format in
                    Text(format.rawValue).tag(format)
                }
            }
            .pickerStyle(.segmented)

            Toggle("Include Draft Entries", isOn: $includeDraftsInExport)
                .tint(AppTheme.accent)

            Button {
                exportErrorMessage = nil
                showingExportConfirmation = true
            } label: {
                HStack {
                    Label("Export Journal Entries", systemImage: "square.and.arrow.up")
                    Spacer()
                    if isExporting {
                        ProgressView()
                    }
                }
            }
            .disabled(isExporting)

            if let exportErrorMessage {
                Text(exportErrorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        } header: {
            Text("Journal Export")
        } footer: {
            Text("Creates a temporary \(exportFormat.rawValue) file for native iOS sharing.")
        }
    }

    private var storageInfoSection: some View {
        Section("Privacy Information") {
            NavigationLink {
                PrivacyInfoView()
            } label: {
                Label("Local vs. Server Storage Details", systemImage: "hand.raised.fill")
            }
        }
    }

    private func performExport() async {
        isExporting = true
        exportErrorMessage = nil
        defer { isExporting = false }
        do {
            let entries = try await repository.fetchEntries(filter: JournalFilter(), sortBy: .newestFirst)
            let url = try JournalExportService.generateExportFile(
                from: entries,
                format: exportFormat,
                includeDrafts: includeDraftsInExport
            )
            exportedFileURL = url
        } catch {
            exportErrorMessage = error.localizedDescription
        }
    }
}

private struct IdentifiableURL: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

private struct ActivityShareView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

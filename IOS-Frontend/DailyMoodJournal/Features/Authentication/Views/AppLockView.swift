import SwiftUI

/// Lock screen protecting local app access using Face ID / Touch ID,
/// device passcode fallback, or a user-configured Keychain App PIN.
struct AppLockView: View {
    @State var viewModel: AppLockViewModel
    @FocusState private var isPINFocused: Bool

    var body: some View {
        ZStack {
            AppTheme.screenBackground
                .ignoresSafeArea()

            VStack(spacing: 24) {
                Spacer()

                VStack(spacing: 14) {
                    Image(systemName: "lock.circle.fill")
                        .font(.system(size: 64))
                        .foregroundStyle(AppTheme.accent)
                        .accessibilityHidden(true)

                    Text("Journal Locked")
                        .font(.title2.weight(.bold))

                    Text("Authenticate to view your private mood logs and reflections.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }

                if let statusMessage = viewModel.statusMessage {
                    Text(statusMessage)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(AppTheme.terracotta)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(AppTheme.terracotta.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: AppTheme.smallCornerRadius, style: .continuous))
                        .padding(.horizontal, 24)
                }

                if viewModel.showPINEntry && viewModel.hasAppPIN {
                    VStack(spacing: 12) {
                        SecureField("Enter App PIN", text: $viewModel.pinInput)
                            .keyboardType(.numberPad)
                            .textContentType(.oneTimeCode)
                            .multilineTextAlignment(.center)
                            .font(.title3.monospacedDigit())
                            .padding()
                            .background(AppTheme.cardBackground)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(AppTheme.cardBorder, lineWidth: 1)
                            )
                            .focused($isPINFocused)
                            .padding(.horizontal, 40)
                            .onSubmit {
                                viewModel.submitAppPIN()
                            }

                        Button {
                            viewModel.submitAppPIN()
                        } label: {
                            Text("Unlock with App PIN")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(AppTheme.accent)
                                .foregroundStyle(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .disabled(viewModel.pinInput.count < AppConfiguration.minPINLength || viewModel.isPINLockedOut)
                        .padding(.horizontal, 40)
                    }
                }

                VStack(spacing: 12) {
                    if viewModel.isBiometricButtonVisible {
                        Button {
                            Task {
                                await viewModel.attemptBiometricUnlock()
                            }
                        } label: {
                            HStack(spacing: 10) {
                                if viewModel.isAuthenticating {
                                    ProgressView()
                                        .tint(.white)
                                } else {
                                    Image(systemName: viewModel.biometricAvailability.systemImageName)
                                }
                                Text("Unlock with \(viewModel.biometricAvailability.displayName)")
                            }
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(AppTheme.accent)
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .disabled(viewModel.isAuthenticating)
                        .accessibilityIdentifier("unlockBiometricButton")
                    }

                    if viewModel.hasAppPIN && !viewModel.showPINEntry {
                        Button {
                            viewModel.showPINEntry = true
                            isPINFocused = true
                        } label: {
                            Label("Unlock with App PIN", systemImage: "key.fill")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(AppTheme.cardBackground)
                                .foregroundStyle(AppTheme.accent)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(AppTheme.accent.opacity(0.35), lineWidth: 1)
                                )
                        }
                        .accessibilityIdentifier("showPINEntryButton")
                    }

                    if viewModel.canUseDevicePasscode && (viewModel.showManualFallbackOption || !viewModel.isBiometricButtonVisible) {
                        Button {
                            Task {
                                await viewModel.attemptDevicePasscodeUnlock()
                            }
                        } label: {
                            Label("Use Device Passcode", systemImage: "lock.open")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(AppTheme.cardBackground)
                                .foregroundStyle(.primary)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(AppTheme.cardBorder, lineWidth: 1)
                                )
                        }
                        .disabled(viewModel.isAuthenticating)
                        .accessibilityIdentifier("unlockDevicePasscodeButton")
                    }

                    if let onSignOut = viewModel.onSignOut {
                        Button("Sign Out & Use Password", role: .destructive) {
                            onSignOut()
                        }
                        .font(.footnote.weight(.semibold))
                        .padding(.top, 6)
                        .accessibilityIdentifier("appLockSignOutButton")
                    }
                }
                .padding(.horizontal, 28)

                Spacer()

                Text("Your App PIN and biometrics stay protected on this iPhone.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 16)
            }
        }
//        .toolbar {
//            ToolbarItemGroup(placement: .keyboard) {
//                Spacer()
//                Button("Done") {
//                    isPINFocused = false
//                }
//            }
//        }
    }
}

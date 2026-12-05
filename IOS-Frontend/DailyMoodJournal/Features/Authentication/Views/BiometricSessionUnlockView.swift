import SwiftUI

struct BiometricSessionUnlockView: View {
    let user: AuthUserProfile
    let authSessionManager: AuthSessionManager

    @State private var showingSignOutConfirm = false

    var body: some View {
        ZStack {
            AppTheme.screenBackground
                .ignoresSafeArea()

            VStack(spacing: 24) {
                Spacer()

                VStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(AppTheme.accent.opacity(0.15))
                            .frame(width: 88, height: 88)
                        Image(systemName: authSessionManager.biometricAvailability.systemImageName)
                            .font(.system(size: 40))
                            .foregroundStyle(AppTheme.accent)
                    }
                    .accessibilityHidden(true)

                    Text("Welcome Back, \(user.displayName)")
                        .font(.title2.weight(.bold))
                        .multilineTextAlignment(.center)

                    Text("Authenticate with \(authSessionManager.biometricAvailability.displayName) to unlock your journal session on this device.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }

                if let errorMsg = authSessionManager.biometricUnlockErrorMessage {
                    AuthBannerView(style: .error, message: errorMsg)
                        .padding(.horizontal, 24)
                }

                VStack(spacing: 12) {
                    AuthPrimaryButton(
                        title: "Unlock with \(authSessionManager.biometricAvailability.displayName)",
                        isLoading: authSessionManager.isAuthenticating,
                        isDisabled: !authSessionManager.biometricAvailability.isAvailable
                    ) {
                        Task {
                            await authSessionManager.unlockSessionWithFaceID()
                        }
                    }
                    .accessibilityIdentifier("faceIDSessionUnlockButton")

                    Button {
                        authSessionManager.fallbackToPasswordAuthentication(
                            message: "Enter your password to unlock your account."
                        )
                    } label: {
                        Label("Sign In with Password", systemImage: "key.fill")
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
                    .accessibilityIdentifier("faceIDPasswordFallbackButton")

                    Button("Sign Out of \(user.email)", role: .destructive) {
                        showingSignOutConfirm = true
                    }
                    .font(.footnote.weight(.medium))
                    .padding(.top, 6)
                }
                .padding(.horizontal, 28)

                Spacer()

                Text("Protected by Apple LocalAuthentication & iOS Keychain")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 16)
            }
        }
        .task {
            if authSessionManager.biometricAvailability.isAvailable {
                await authSessionManager.unlockSessionWithFaceID()
            }
        }
        .confirmationDialog("Sign Out?", isPresented: $showingSignOutConfirm, titleVisibility: .visible) {
            Button("Sign Out", role: .destructive) {
                Task {
                    await authSessionManager.logout()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Signing out removes saved session tokens from this device Keychain.")
        }
    }
}

struct FaceIDSetupPromptSheet: View {
    @Environment(\.dismiss) private var dismiss
    let authSessionManager: AuthSessionManager

    @State private var isEnabling = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Spacer()

                ZStack {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(AppTheme.accent.opacity(0.15))
                        .frame(width: 84, height: 84)
                    Image(systemName: authSessionManager.biometricAvailability.systemImageName)
                        .font(.system(size: 40))
                        .foregroundStyle(AppTheme.accent)
                }

                VStack(spacing: 8) {
                    Text("Enable \(authSessionManager.biometricAvailability.displayName)")
                        .font(.title2.weight(.bold))

                    Text("Use \(authSessionManager.biometricAvailability.displayName) to quickly unlock your signed-in session on this device. Your session credential stays protected inside the iOS Keychain using biometric access control.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 20)

                if let errorMessage {
                    AuthBannerView(style: .error, message: errorMessage)
                        .padding(.horizontal, 20)
                }

                VStack(spacing: 12) {
                    AuthPrimaryButton(
                        title: "Enable \(authSessionManager.biometricAvailability.displayName)",
                        isLoading: isEnabling
                    ) {
                        Task {
                            isEnabling = true
                            errorMessage = nil
                            do {
                                try await authSessionManager.enableFaceIDSessionUnlock()
                                dismiss()
                            } catch {
                                errorMessage = error.localizedDescription
                            }
                            isEnabling = false
                        }
                    }

                    Button("Not Now") {
                        authSessionManager.dismissFaceIDOptInPrompt()
                        dismiss()
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
                }
                .padding(.horizontal, 24)

                Spacer()
            }
            .navigationTitle("Quick Unlock Setup")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

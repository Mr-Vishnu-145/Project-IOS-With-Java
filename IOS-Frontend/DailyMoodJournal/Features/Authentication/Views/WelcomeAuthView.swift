import SwiftUI

struct WelcomeAuthView: View {
    let authSessionManager: AuthSessionManager
    let authService: any AuthServicing

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.screenBackground
                    .ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 28) {
                        Spacer(minLength: 36)

                        VStack(spacing: 14) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 28, style: .continuous)
                                    .fill(AppTheme.accent.opacity(0.16))
                                    .frame(width: 92, height: 92)
                                Image(systemName: "book.pages.fill")
                                    .font(.system(size: 42, weight: .medium))
                                    .foregroundStyle(AppTheme.accent)
                            }

                            Text("Daily Mood & Journal")
                                .font(.title.weight(.bold))
                                .multilineTextAlignment(.center)

                            Text("A private, mindful space for daily reflections, mood trends, streaks, and Calm Corner moments.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 16)
                        }

                        if let notice = authSessionManager.sessionNoticeMessage {
                            AuthBannerView(style: .info, message: notice)
                        }

                        VStack(spacing: 12) {
                            featureRow(
                                icon: "lock.shield.fill",
                                title: "Private & Account-Isolated",
                                subtitle: "Your journal reflections stay protected and strictly restricted to your account."
                            )
                            featureRow(
                                icon: authSessionManager.biometricAvailability.systemImageName,
                                title: "Optional Face ID Protection",
                                subtitle: "Use native iOS Face ID & Keychain access control for rapid device unlock."
                            )
                            featureRow(
                                icon: "leaf.fill",
                                title: "Guided Prompts & Calm Corner",
                                subtitle: "Explore daily gratitude prompts, breathing exercises, and gentle mood insights."
                            )
                        }
                        .padding(16)
                        .background(AppTheme.cardBackground)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(AppTheme.cardBorder, lineWidth: 1)
                        )

                        VStack(spacing: 12) {
                            NavigationLink {
                                LoginView(
                                    viewModel: LoginViewModel(authSessionManager: authSessionManager),
                                    authSessionManager: authSessionManager,
                                    authService: authService
                                )
                            } label: {
                                Text("Sign In")
                                    .font(.headline)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(AppTheme.accent)
                                    .foregroundStyle(.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .accessibilityIdentifier("welcomeSignInButton")

                            NavigationLink {
                                SignupView(
                                    viewModel: SignupViewModel(authSessionManager: authSessionManager),
                                    authSessionManager: authSessionManager,
                                    authService: authService
                                )
                            } label: {
                                Text("Create Account")
                                    .font(.headline)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(AppTheme.cardBackground)
                                    .foregroundStyle(AppTheme.accent)
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .stroke(AppTheme.accent.opacity(0.45), lineWidth: 1.5)
                                    )
                            }
                            .accessibilityIdentifier("welcomeCreateAccountButton")
                        }

                        Spacer(minLength: 16)
                    }
                    .padding(.horizontal, 24)
                }
            }
        }
    }

    private func featureRow(icon: String, title: String, subtitle: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(AppTheme.accent)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
    }
}

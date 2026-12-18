import SwiftUI

struct LoginView: View {
    @State var viewModel: LoginViewModel
    let authSessionManager: AuthSessionManager
    let authService: any AuthServicing

    var body: some View {
        ZStack {
            AppTheme.screenBackground
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Welcome Back")
                            .font(.title2.weight(.bold))
                        Text("Sign in to access your private mood logs and reflections.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    if let notice = authSessionManager.sessionNoticeMessage {
                        AuthBannerView(style: .info, message: notice)
                    }

                    if let error = viewModel.serverErrorMessage {
                        AuthBannerView(style: .error, message: error)
                    }

                    VStack(spacing: 16) {
                        AuthLabeledField(
                            label: "Email Address",
                            systemImage: "envelope",
                            placeholder: "you@example.com",
                            text: $viewModel.email,
                            keyboardType: .emailAddress,
                            textContentType: .emailAddress,
                            errorMessage: viewModel.emailError
                        )

                        AuthSecureInputField(
                            label: "Password",
                            placeholder: "Enter your password",
                            text: $viewModel.password,
                            isVisible: $viewModel.isPasswordVisible,
                            textContentType: .password,
                            errorMessage: viewModel.passwordError
                        )
                    }

                    HStack {
                        Spacer()
                        NavigationLink {
                            ForgotPasswordView(
                                viewModel: PasswordRecoveryViewModel(
                                    authService: authService,
                                    initialEmail: viewModel.email
                                )
                            )
                        } label: {
                            Text("Forgot Password?")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(AppTheme.accent)
                        }
                    }

                    AuthPrimaryButton(
                        title: "Sign In",
                        isLoading: viewModel.isSubmitting
                    ) {
                        Task {
                            await viewModel.submit()
                        }
                    }
                    .accessibilityIdentifier("loginSubmitButton")

                    HStack(spacing: 12) {
                        Rectangle()
                            .fill(AppTheme.cardBorder)
                            .frame(height: 1)
                        Text("or")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                        Rectangle()
                            .fill(AppTheme.cardBorder)
                            .frame(height: 1)
                    }

                    Button {
                        Task {
                            await viewModel.signInWithGoogle()
                        }
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "g.circle.fill")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(AppTheme.accent)
                            Text("Continue with Google")
                                .font(.headline)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(AppTheme.cardBackground)
                        .foregroundStyle(.primary)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(AppTheme.cardBorder, lineWidth: 1)
                        )
                    }
                    .disabled(viewModel.isSubmitting)
                    .opacity(viewModel.isSubmitting ? 0.65 : 1.0)
                    .accessibilityIdentifier("loginGoogleSignInButton")

                    HStack {
                        Spacer()
                        Text("New to Daily Mood Journal?")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        NavigationLink {
                            SignupView(
                                viewModel: SignupViewModel(authSessionManager: authSessionManager),
                                authSessionManager: authSessionManager,
                                authService: authService
                            )
                        } label: {
                            Text("Create Account")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(AppTheme.accent)
                        }
                        Spacer()
                    }
                    .padding(.top, 4)
                }
                .padding(24)
            }
        }
        .navigationTitle("Sign In")
        .navigationBarTitleDisplayMode(.inline)
    }
}

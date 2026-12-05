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

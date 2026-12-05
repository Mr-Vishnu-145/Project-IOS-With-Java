import SwiftUI

struct SignupView: View {
    @Environment(\.dismiss) private var dismiss
    @State var viewModel: SignupViewModel
    let authSessionManager: AuthSessionManager
    let authService: any AuthServicing

    var body: some View {
        ZStack {
            AppTheme.screenBackground
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Create Your Private Account")
                            .font(.title2.weight(.bold))
                        Text("Your entries belong solely to you. Administrators cannot read private reflections.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    if let serverError = viewModel.serverErrorMessage {
                        AuthBannerView(style: .error, message: serverError)
                    }

                    VStack(spacing: 16) {
                        AuthLabeledField(
                            label: "Full Name",
                            systemImage: "person",
                            placeholder: "Your full name",
                            text: $viewModel.fullName,
                            textContentType: .name,
                            autocapitalization: .words,
                            errorMessage: viewModel.nameError
                        )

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
                            placeholder: "At least 8 characters",
                            text: $viewModel.password,
                            isVisible: $viewModel.isPasswordVisible,
                            textContentType: .newPassword,
                            errorMessage: viewModel.passwordError
                        )

                        if !viewModel.password.isEmpty {
                            PasswordStrengthMeterView(assessment: viewModel.passwordStrength)
                        }

                        AuthSecureInputField(
                            label: "Confirm Password",
                            placeholder: "Re-enter your password",
                            text: $viewModel.confirmPassword,
                            isVisible: $viewModel.isConfirmPasswordVisible,
                            textContentType: .newPassword,
                            errorMessage: viewModel.confirmPasswordError
                        )
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Toggle(isOn: $viewModel.acceptedPrivacyNotice) {
                            Text("I understand my entries are linked only to my account and agree to the privacy notice.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .tint(AppTheme.accent)

                        if let privacyErr = viewModel.privacyAgreementError {
                            Text(privacyErr)
                                .font(.caption)
                                .foregroundStyle(AppTheme.terracotta)
                        }
                    }

                    AuthPrimaryButton(
                        title: "Create Account",
                        isLoading: viewModel.isSubmitting
                    ) {
                        Task {
                            await viewModel.submit()
                        }
                    }
                    .accessibilityIdentifier("signupSubmitButton")

                    HStack {
                        Spacer()
                        Text("Already have an account?")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        NavigationLink {
                            LoginView(
                                viewModel: LoginViewModel(authSessionManager: authSessionManager),
                                authSessionManager: authSessionManager,
                                authService: authService
                            )
                        } label: {
                            Text("Sign In")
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
        .navigationTitle("Create Account")
        .navigationBarTitleDisplayMode(.inline)
    }
}

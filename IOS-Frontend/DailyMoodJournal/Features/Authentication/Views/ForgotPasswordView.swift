import SwiftUI

struct ForgotPasswordView: View {
    @State var viewModel: PasswordRecoveryViewModel

    var body: some View {
        ZStack {
            AppTheme.screenBackground
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Reset Password")
                            .font(.title2.weight(.bold))
                        Text("Enter your account email. If password recovery email delivery is enabled, a single-use reset token will be sent.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    if let error = viewModel.errorMessage {
                        AuthBannerView(style: .error, message: error)
                    }

                    if let success = viewModel.successMessage {
                        AuthBannerView(style: .success, message: success)
                    }

                    AuthLabeledField(
                        label: "Email Address",
                        systemImage: "envelope",
                        placeholder: "you@example.com",
                        text: $viewModel.email,
                        keyboardType: .emailAddress,
                        textContentType: .emailAddress
                    )

                    AuthPrimaryButton(
                        title: "Send Reset Instructions",
                        isLoading: viewModel.isSubmitting
                    ) {
                        Task {
                            await viewModel.requestResetEmail()
                        }
                    }

                    Divider()

                    NavigationLink {
                        ResetPasswordView(viewModel: viewModel)
                    } label: {
                        HStack {
                            Image(systemName: "key.fill")
                            Text("I Already Have a Reset Token")
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption)
                        }
                        .font(.subheadline.weight(.semibold))
                        .padding(14)
                        .background(AppTheme.cardBackground)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(AppTheme.cardBorder, lineWidth: 1)
                        )
                    }
                    .foregroundStyle(AppTheme.accent)
                }
                .padding(24)
            }
        }
        .navigationTitle("Forgot Password")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ResetPasswordView: View {
    @Environment(\.dismiss) private var dismiss
    @State var viewModel: PasswordRecoveryViewModel

    var body: some View {
        ZStack {
            AppTheme.screenBackground
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Enter Reset Token")
                            .font(.title2.weight(.bold))
                        Text("Paste the single-use verification token sent to your email and choose a strong new password.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    if let error = viewModel.errorMessage {
                        AuthBannerView(style: .error, message: error)
                    }

                    if let success = viewModel.successMessage {
                        AuthBannerView(style: .success, message: success)
                    }

                    AuthLabeledField(
                        label: "Reset Token",
                        systemImage: "number",
                        placeholder: "Paste verification token",
                        text: $viewModel.resetToken
                    )

                    AuthSecureInputField(
                        label: "New Password",
                        placeholder: "At least 8 characters",
                        text: $viewModel.newPassword,
                        isVisible: $viewModel.isPasswordVisible,
                        textContentType: .newPassword
                    )

                    if !viewModel.newPassword.isEmpty {
                        PasswordStrengthMeterView(assessment: viewModel.passwordStrength)
                    }

                    AuthSecureInputField(
                        label: "Confirm New Password",
                        placeholder: "Re-enter new password",
                        text: $viewModel.confirmPassword,
                        isVisible: $viewModel.isPasswordVisible,
                        textContentType: .newPassword
                    )

                    if viewModel.didCompleteReset {
                        AuthPrimaryButton(title: "Return to Sign In", isLoading: false) {
                            dismiss()
                        }
                    } else {
                        AuthPrimaryButton(
                            title: "Update Password",
                            isLoading: viewModel.isSubmitting
                        ) {
                            Task {
                                await viewModel.submitNewPassword()
                            }
                        }
                    }
                }
                .padding(24)
            }
        }
        .navigationTitle("Set New Password")
        .navigationBarTitleDisplayMode(.inline)
    }
}

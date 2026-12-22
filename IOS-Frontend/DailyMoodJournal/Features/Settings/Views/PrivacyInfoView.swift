import SwiftUI

/// Explains clearly how data persistence, Keychain, LocalAuthentication, and UI privacy controls work,
/// including honest security boundaries and limitations.
struct PrivacyInfoView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                infoCard(
                    title: "Where Your Data Is Stored",
                    systemImage: "server.rack",
                    bodyText: "Your journal entries, moods, and reflection responses are persisted via the configured Java Spring Boot REST API in PostgreSQL. App settings, reminder schedules, theme preferences, and a minimal widget snapshot are stored locally on your device."
                )

                infoCard(
                    title: "What App Lock & Face ID Do",
                    systemImage: "faceid",
                    bodyText: "Enabling App Lock uses Apple's LocalAuthentication framework (Face ID, Touch ID, or device passcode) to gate access to the app UI. Biometric data never leaves Apple's Secure Enclave and is never read, stored, or transmitted by this app."
                )

                infoCard(
                    title: "Important Security Distinctions",
                    systemImage: "exclamationmark.shield",
                    bodyText: "App Lock and App Switcher Privacy Blur protect the on-screen interface; they do not individually encrypt rows inside the PostgreSQL database or guarantee OS-level screenshot immunity. Keep a strong iPhone passcode and secure server transport enabled."
                )

                infoCard(
                    title: "Optional App PIN & Keychain",
                    systemImage: "key.fill",
                    bodyText: "If you create an optional App PIN, a cryptographically random 16-byte salt is generated and the PIN is derived with 120,000-round PBKDF2-HMAC-SHA256 before saving to the iOS Keychain with failed-attempt lockout protection. For strongest device security, iOS Face ID / Touch ID and your device passcode remain prioritized."
                )
            }
            .padding()
        }
        .background(AppTheme.screenBackground.ignoresSafeArea())
        .navigationTitle("Privacy & Security")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func infoCard(title: String, systemImage: String, bodyText: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: systemImage)
                .font(.headline)
                .foregroundStyle(AppTheme.accent)

            Text(bodyText)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .journalCardStyle()
    }
}

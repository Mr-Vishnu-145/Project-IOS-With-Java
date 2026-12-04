import SwiftUI

/// Explains clearly how local persistence, iOS Data Protection, and LocalAuthentication work,
/// including security boundaries and limitations.
struct PrivacyInfoView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                infoCard(
                    title: "On-Device Storage Only",
                    systemImage: "iphone.gen3",
                    bodyText: "All journal entries, moods, and drafts are stored locally on your iPhone using Apple's SwiftData framework. This app has no backend server, no cloud sync, no analytics SDKs, and never sends your notes off your device."
                )

                infoCard(
                    title: "What App Lock & Face ID Do",
                    systemImage: "faceid",
                    bodyText: "Enabling App Lock uses Apple's LocalAuthentication framework (Face ID, Touch ID, or device passcode) to protect opening the app UI. Your biometric data never leaves Apple's Secure Enclave and is never read, stored, or transmitted by this app."
                )

                infoCard(
                    title: "Important Security Distinction",
                    systemImage: "exclamationmark.shield",
                    bodyText: "Biometric App Lock controls access to the app interface—it does not individually encrypt every record inside the SwiftData SQLite database. Full-disk protection relies on your iPhone's system passcode and iOS Data Protection. Always keep a strong iPhone passcode enabled."
                )

                infoCard(
                    title: "Optional App PIN & Keychain",
                    systemImage: "key.fill",
                    bodyText: "If you create an optional App PIN, a random salt is generated and only the salted SHA-256 hash is stored in the iOS Keychain. No PIN or password is ever hardcoded in the app."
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

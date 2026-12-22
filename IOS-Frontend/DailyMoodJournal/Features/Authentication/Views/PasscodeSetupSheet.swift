import SwiftUI

/// Modal sheet allowing the user to configure or update a custom 4–6 digit App PIN
/// stored securely as a salted SHA-256 hash inside the iOS Keychain.
struct PasscodeSetupSheet: View {
    @Environment(\.dismiss) private var dismiss

    let onSavePIN: (String) throws -> Void

    @State private var pin: String = ""
    @State private var confirmPIN: String = ""
    @State private var errorMessage: String?
    @FocusState private var isFieldFocused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField(
                        "New PIN (\(AppConfiguration.minPINLength)–\(AppConfiguration.maxPINLength) digits)",
                        text: $pin
                    )
                    .keyboardType(.numberPad)
                    .focused($isFieldFocused)

                    SecureField("Confirm PIN", text: $confirmPIN)
                        .keyboardType(.numberPad)
                        .focused($isFieldFocused)
                } header: {
                    Text("App PIN")
                } footer: {
                    Text("Your PIN is hardened with PBKDF2-HMAC-SHA256 and a random salt before being saved in the iOS Keychain. It is never stored in plain text.")
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                            .font(.footnote)
                    }
                }
            }
            .navigationTitle("Set App PIN")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        save()
                    }
                    .disabled(pin.isEmpty || confirmPIN.isEmpty)
                }
//                ToolbarItemGroup(placement: .keyboard) {
//                    Spacer()
//                    Button("Done") {
//                        isFieldFocused = false
//                    }
//                }
            }
        }
    }

    private func save() {
        errorMessage = nil

        guard KeychainService.isValidPINFormat(pin) else {
            errorMessage = "PIN must be \(AppConfiguration.minPINLength) to \(AppConfiguration.maxPINLength) numeric digits."
            return
        }

        guard pin == confirmPIN else {
            errorMessage = "The two PIN entries do not match."
            return
        }

        do {
            try onSavePIN(pin)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

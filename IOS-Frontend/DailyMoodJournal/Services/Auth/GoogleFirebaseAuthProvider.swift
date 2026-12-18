import FirebaseAuth
import FirebaseCore
import Foundation
import GoogleSignIn
import UIKit

/// Abstracts Google Sign-In + Firebase Authentication token retrieval for MVVM & unit testing.
protocol GoogleFirebaseAuthenticating: Sendable {
    func signInAndFetchFirebaseIDToken() async throws -> String
    func signOut()
}

/// Bridges Google Sign-In (`GoogleSignIn-iOS`) with `FirebaseAuth` to obtain a verified Firebase ID token.
final class GoogleFirebaseAuthProvider: GoogleFirebaseAuthenticating, @unchecked Sendable {

    func signInAndFetchFirebaseIDToken() async throws -> String {
        guard let clientID = FirebaseApp.app()?.options.clientID, !clientID.isEmpty else {
            throw AuthError.serviceUnavailable("Firebase is not configured with a valid Google OAuth client ID.")
        }

        let presentingViewController = try await MainActor.run {
            try Self.topViewController()
        }

        let googleTokens: (idToken: String, accessToken: String)
        do {
            googleTokens = try await performGoogleSignIn(
                clientID: clientID,
                presenting: presentingViewController
            )
        } catch let error as AuthError {
            throw error
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw mapGoogleSignInError(error)
        }

        do {
            let credential = GoogleAuthProvider.credential(
                withIDToken: googleTokens.idToken,
                accessToken: googleTokens.accessToken
            )
            let authResult = try await Auth.auth().signIn(with: credential)
            let firebaseIDToken = try await authResult.user.getIDToken()
            guard !firebaseIDToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw AuthError.server("Firebase did not return a valid ID token.")
            }
            return firebaseIDToken
        } catch let error as AuthError {
            throw error
        } catch {
            throw mapFirebaseAuthError(error)
        }
    }

    func signOut() {
        if FirebaseApp.app() != nil {
            GIDSignIn.sharedInstance.signOut()
            try? Auth.auth().signOut()
        }
    }

    // MARK: - Helpers

    @MainActor
    private func performGoogleSignIn(
        clientID: String,
        presenting viewController: UIViewController
    ) async throws -> (idToken: String, accessToken: String) {
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        let signInResult = try await GIDSignIn.sharedInstance.signIn(withPresenting: viewController)
        guard let idToken = signInResult.user.idToken?.tokenString, !idToken.isEmpty else {
            throw AuthError.invalidCredentials("Google Sign-In did not return an ID token.")
        }
        let accessToken = signInResult.user.accessToken.tokenString
        return (idToken: idToken, accessToken: accessToken)
    }

    @MainActor
    private static func topViewController() throws -> UIViewController {
        let scenes = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive || $0.activationState == .foregroundInactive }

        let keyWindow = scenes
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)
            ?? scenes.flatMap(\.windows).first

        guard var top = keyWindow?.rootViewController else {
            throw AuthError.server("Unable to present Google Sign-In from the current window.")
        }
        while let presented = top.presentedViewController {
            top = presented
        }
        return top
    }

    private func mapGoogleSignInError(_ error: Error) -> AuthError {
        let nsError = error as NSError
        if nsError.domain == GIDSignInError.errorDomain && nsError.code == GIDSignInError.canceled.rawValue {
            return .validation("Google sign-in was cancelled.")
        }
        if nsError.domain == NSURLErrorDomain {
            return .networkUnavailable("Network connection lost during Google Sign-In. Please try again.")
        }
        return .invalidCredentials(error.localizedDescription)
    }

    private func mapFirebaseAuthError(_ error: Error) -> AuthError {
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain {
            return .networkUnavailable("Unable to reach Firebase Authentication. Please check your internet connection.")
        }
        if nsError.domain == AuthErrorDomain,
           let code = AuthErrorCode.Code(rawValue: nsError.code) {
            switch code {
            case .networkError:
                return .networkUnavailable("Unable to reach Firebase Authentication. Please check your internet connection.")
            case .accountExistsWithDifferentCredential, .emailAlreadyInUse, .credentialAlreadyInUse:
                return .conflict("An account already exists with a different sign-in method. Try signing in with your email and password.")
            case .invalidCredential, .userTokenExpired, .invalidUserToken:
                return .invalidCredentials("Your Google or Firebase credentials are invalid or expired. Please try again.")
            case .userDisabled:
                return .accountSuspended("This account has been disabled.")
            case .tooManyRequests:
                return .rateLimited("Too many authentication attempts. Please wait a moment and try again.")
            default:
                break
            }
        }
        return .server("Firebase authentication failed: \(error.localizedDescription)")
    }
}

import Foundation

enum AuthError: LocalizedError, Equatable {
    case invalidURL
    case validation(String)
    case invalidCredentials(String)
    case accountSuspended(String)
    case conflict(String)
    case rateLimited(String)
    case serviceUnavailable(String)
    case networkUnavailable(String)
    case server(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid authentication server URL."
        case .validation(let message),
             .invalidCredentials(let message),
             .accountSuspended(let message),
             .conflict(let message),
             .rateLimited(let message),
             .serviceUnavailable(let message),
             .networkUnavailable(let message),
             .server(let message):
            return message
        }
    }

    var isAuthenticationRejection: Bool {
        switch self {
        case .invalidCredentials, .accountSuspended:
            return true
        default:
            return false
        }
    }
}

private struct AuthServerErrorBody: Decodable {
    let message: String?
    let error: String?
}

protocol AuthServicing: Sendable {
    func signup(displayName: String, email: String, password: String) async throws -> AuthSessionResponse
    func login(email: String, password: String) async throws -> AuthSessionResponse
    func loginWithFirebase(idToken: String) async throws -> AuthSessionResponse
    func refresh(refreshToken: String) async throws -> AuthSessionResponse
    func logout(accessToken: String?, refreshToken: String?) async
    func fetchCurrentProfile(accessToken: String) async throws -> AuthUserProfile
    func forgotPassword(email: String) async throws -> String
    func resetPassword(token: String, newPassword: String) async throws -> String
}

final class RemoteAuthService: AuthServicing, @unchecked Sendable {

    private let authBaseURL: URL
    private let session: URLSession
    private let decoder: JSONDecoder
    private let encoder: JSONEncoder

    private static let isoFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let isoBasic: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    init(
        authBaseURL: URL = AppConfiguration.authBaseURL,
        session: URLSession = .shared
    ) {
        self.authBaseURL = authBaseURL
        self.session = session
        self.encoder = JSONEncoder()

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let str = try container.decode(String.self)
            if let date = Self.isoFractional.date(from: str) ?? Self.isoBasic.date(from: str) {
                return date
            }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid date: \(str)")
        }
        self.decoder = decoder
    }

    func signup(displayName: String, email: String, password: String) async throws -> AuthSessionResponse {
        let body = [
            "displayName": displayName.trimmingCharacters(in: .whitespacesAndNewlines),
            "email": AuthValidation.normalizedEmail(email),
            "password": password
        ]
        return try await postJSON(path: "signup", body: body, decode: AuthSessionResponse.self)
    }

    func login(email: String, password: String) async throws -> AuthSessionResponse {
        let body = [
            "email": AuthValidation.normalizedEmail(email),
            "password": password
        ]
        return try await postJSON(path: "login", body: body, decode: AuthSessionResponse.self)
    }

    func loginWithFirebase(idToken: String) async throws -> AuthSessionResponse {
        guard let endpointPath = AppConfiguration.firebaseAuthEndpointPath,
              !endpointPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw AuthError.serviceUnavailable(
                "Google Sign-In cannot complete yet because the backend Firebase verification endpoint is not configured."
            )
        }
        let body = ["idToken": idToken]
        return try await postJSON(path: endpointPath, body: body, decode: AuthSessionResponse.self)
    }

    func refresh(refreshToken: String) async throws -> AuthSessionResponse {
        let body = ["refreshToken": refreshToken]
        return try await postJSON(path: "refresh", body: body, decode: AuthSessionResponse.self)
    }

    func logout(accessToken: String?, refreshToken: String?) async {
        var request = URLRequest(url: authBaseURL.appendingPathComponent("logout"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let accessToken {
            request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        }
        if let refreshToken {
            request.httpBody = try? encoder.encode(["refreshToken": refreshToken])
        }
        _ = try? await session.data(for: request)
    }

    func fetchCurrentProfile(accessToken: String) async throws -> AuthUserProfile {
        var request = URLRequest(url: authBaseURL.appendingPathComponent("me"))
        request.httpMethod = "GET"
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        return try await perform(request, decode: AuthUserProfile.self)
    }

    func forgotPassword(email: String) async throws -> String {
        let body = ["email": AuthValidation.normalizedEmail(email)]
        let response = try await postJSON(path: "forgot-password", body: body, decode: GenericMessagePayload.self)
        return response.message
    }

    func resetPassword(token: String, newPassword: String) async throws -> String {
        let body = [
            "token": token.trimmingCharacters(in: .whitespacesAndNewlines),
            "newPassword": newPassword
        ]
        let response = try await postJSON(path: "reset-password", body: body, decode: GenericMessagePayload.self)
        return response.message
    }

    // MARK: - HTTP Helpers

    private func postJSON<T: Decodable>(
        path: String,
        body: [String: String],
        decode type: T.Type
    ) async throws -> T {
        var request = URLRequest(url: authBaseURL.appendingPathComponent(path))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try encoder.encode(body)
        return try await perform(request, decode: type)
    }

    private func perform<T: Decodable>(_ request: URLRequest, decode type: T.Type) async throws -> T {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch let urlError as URLError where urlError.code == .cancelled {
            throw CancellationError()
        } catch {
            throw AuthError.networkUnavailable("Unable to connect to the server. Please check your internet connection.")
        }

        guard let http = response as? HTTPURLResponse else {
            throw AuthError.server("Invalid response from authentication server.")
        }

        if (200...299).contains(http.statusCode) {
            do {
                return try decoder.decode(type, from: data)
            } catch {
                throw AuthError.server("Could not decode response from server.")
            }
        }

        let parsed = try? decoder.decode(AuthServerErrorBody.self, from: data)
        let msg = parsed?.message ?? parsed?.error

        switch http.statusCode {
        case 400:
            throw AuthError.validation(msg ?? "Please check your input and try again.")
        case 401:
            throw AuthError.invalidCredentials(msg ?? "Invalid email or password.")
        case 403:
            throw AuthError.accountSuspended(msg ?? "This account cannot access this resource.")
        case 409:
            throw AuthError.conflict(msg ?? "An account with this email already exists.")
        case 429:
            throw AuthError.rateLimited(msg ?? "Too many attempts. Please wait a moment before trying again.")
        case 503:
            throw AuthError.serviceUnavailable(msg ?? "Email recovery service is not configured on the server.")
        default:
            throw AuthError.server(msg ?? "Server error (\(http.statusCode)). Please try again.")
        }
    }
}

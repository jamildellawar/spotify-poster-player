import Foundation
import AuthenticationServices

@Observable
final class SpotifyAuthService {

    private(set) var isAuthenticated = false
    private var currentToken: SpotifyToken?
    private var codeVerifier: String?

    private static let tokenKeychainKey = "spotify_token"

    init() {
        loadStoredToken()
    }

    // MARK: - Auth Flow

    /// Build the Spotify authorization URL with PKCE challenge.
    func buildAuthURL() -> URL {
        let verifier = PKCEHelper.generateCodeVerifier()
        codeVerifier = verifier
        let challenge = PKCEHelper.codeChallenge(for: verifier)

        var components = URLComponents(string: SpotifyConstants.authorizationEndpoint)!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: SpotifyConstants.clientID),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: SpotifyConstants.redirectURI),
            URLQueryItem(name: "scope", value: SpotifyConstants.scopes),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "code_challenge", value: challenge),
        ]
        return components.url!
    }

    /// Exchange the authorization code for tokens.
    func handleCallback(url: URL) async throws {
        guard let code = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first(where: { $0.name == "code" })?.value
        else {
            throw AuthError.noCodeInCallback
        }

        guard let verifier = codeVerifier else {
            throw AuthError.missingCodeVerifier
        }

        let token = try await exchangeCode(code, verifier: verifier)
        codeVerifier = nil
        try storeToken(token)
        currentToken = token
        isAuthenticated = true
    }

    /// Get a valid access token, refreshing if necessary.
    func validAccessToken() async throws -> String {
        guard var token = currentToken else {
            throw AuthError.notAuthenticated
        }

        if token.isExpired {
            guard let refreshToken = token.refreshToken else {
                throw AuthError.noRefreshToken
            }
            token = try await refreshAccessToken(refreshToken)
            try storeToken(token)
            currentToken = token
        }

        return token.accessToken
    }

    func logout() {
        currentToken = nil
        isAuthenticated = false
        try? KeychainService.delete(key: Self.tokenKeychainKey)
    }

    // MARK: - Private

    private func exchangeCode(_ code: String, verifier: String) async throws -> SpotifyToken {
        var request = URLRequest(url: URL(string: SpotifyConstants.tokenEndpoint)!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        let body = [
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": SpotifyConstants.redirectURI,
            "client_id": SpotifyConstants.clientID,
            "code_verifier": verifier,
        ]
        request.httpBody = body
            .map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? $0.value)" }
            .joined(separator: "&")
            .data(using: .utf8)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200
        else {
            throw AuthError.tokenExchangeFailed
        }

        return try JSONDecoder().decode(SpotifyToken.self, from: data)
    }

    private func refreshAccessToken(_ refreshToken: String) async throws -> SpotifyToken {
        var request = URLRequest(url: URL(string: SpotifyConstants.tokenEndpoint)!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        let body = [
            "grant_type": "refresh_token",
            "refresh_token": refreshToken,
            "client_id": SpotifyConstants.clientID,
        ]
        request.httpBody = body
            .map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? $0.value)" }
            .joined(separator: "&")
            .data(using: .utf8)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200
        else {
            throw AuthError.tokenRefreshFailed
        }

        var newToken = try JSONDecoder().decode(SpotifyToken.self, from: data)
        // Spotify may not return a new refresh token — keep the old one
        if newToken.refreshToken == nil {
            newToken = SpotifyToken(
                accessToken: newToken.accessToken,
                refreshToken: refreshToken,
                expiresIn: newToken.expiresIn,
                tokenType: newToken.tokenType,
                scope: newToken.scope
            )
        }
        return newToken
    }

    private func storeToken(_ token: SpotifyToken) throws {
        let data = try JSONEncoder().encode(token)
        try KeychainService.save(key: Self.tokenKeychainKey, data: data)
    }

    private func loadStoredToken() {
        guard let data = KeychainService.load(key: Self.tokenKeychainKey),
              let token = try? JSONDecoder().decode(SpotifyToken.self, from: data)
        else {
            return
        }
        currentToken = token
        isAuthenticated = true
    }
}

enum AuthError: LocalizedError, Equatable {
    case noCodeInCallback
    case missingCodeVerifier
    case notAuthenticated
    case noRefreshToken
    case tokenExchangeFailed
    case tokenRefreshFailed

    var errorDescription: String? {
        switch self {
        case .noCodeInCallback: "No authorization code found in the callback URL."
        case .missingCodeVerifier: "PKCE code verifier is missing. Please restart the auth flow."
        case .notAuthenticated: "You are not logged in to Spotify."
        case .noRefreshToken: "No refresh token available. Please log in again."
        case .tokenExchangeFailed: "Failed to exchange authorization code for tokens."
        case .tokenRefreshFailed: "Failed to refresh the access token."
        }
    }
}

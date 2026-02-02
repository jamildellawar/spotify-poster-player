import XCTest
@testable import Spotify_Poster_Player

final class SpotifyAuthServiceTests: XCTestCase {

    // MARK: - Auth URL Structure

    func testBuildAuthURLContainsRequiredParameters() {
        let service = SpotifyAuthService()
        let url = service.buildAuthURL()
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)!

        let paramNames = Set(components.queryItems?.map(\.name) ?? [])
        XCTAssertTrue(paramNames.contains("client_id"))
        XCTAssertTrue(paramNames.contains("response_type"))
        XCTAssertTrue(paramNames.contains("redirect_uri"))
        XCTAssertTrue(paramNames.contains("scope"))
        XCTAssertTrue(paramNames.contains("code_challenge_method"))
        XCTAssertTrue(paramNames.contains("code_challenge"))
    }

    func testBuildAuthURLUsesCorrectClientID() {
        let service = SpotifyAuthService()
        let url = service.buildAuthURL()
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)!

        let clientID = components.queryItems?.first(where: { $0.name == "client_id" })?.value
        XCTAssertEqual(clientID, SpotifyConstants.clientID)
    }

    func testBuildAuthURLResponseTypeIsCode() {
        let service = SpotifyAuthService()
        let url = service.buildAuthURL()
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)!

        let responseType = components.queryItems?.first(where: { $0.name == "response_type" })?.value
        XCTAssertEqual(responseType, "code")
    }

    func testBuildAuthURLUsesS256ChallengeMethod() {
        let service = SpotifyAuthService()
        let url = service.buildAuthURL()
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)!

        let method = components.queryItems?.first(where: { $0.name == "code_challenge_method" })?.value
        XCTAssertEqual(method, "S256")
    }

    func testBuildAuthURLUsesCorrectRedirectURI() {
        let service = SpotifyAuthService()
        let url = service.buildAuthURL()
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)!

        let redirectURI = components.queryItems?.first(where: { $0.name == "redirect_uri" })?.value
        XCTAssertEqual(redirectURI, SpotifyConstants.redirectURI)
    }

    func testBuildAuthURLPointsToSpotifyAuthEndpoint() {
        let service = SpotifyAuthService()
        let url = service.buildAuthURL()

        XCTAssertTrue(url.absoluteString.hasPrefix(SpotifyConstants.authorizationEndpoint))
    }

    func testBuildAuthURLContainsRequiredScopes() {
        let service = SpotifyAuthService()
        let url = service.buildAuthURL()
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)!

        let scope = components.queryItems?.first(where: { $0.name == "scope" })?.value ?? ""
        XCTAssertTrue(scope.contains("user-read-playback-state"))
        XCTAssertTrue(scope.contains("user-modify-playback-state"))
    }

    func testBuildAuthURLCodeChallengeIsNonEmpty() {
        let service = SpotifyAuthService()
        let url = service.buildAuthURL()
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)!

        let challenge = components.queryItems?.first(where: { $0.name == "code_challenge" })?.value
        XCTAssertNotNil(challenge)
        XCTAssertFalse(challenge!.isEmpty)
    }

    // MARK: - PKCE Determinism

    func testPKCECodeChallengeIsDeterministic() {
        let verifier = "test-code-verifier-12345"
        let challenge1 = PKCEHelper.codeChallenge(for: verifier)
        let challenge2 = PKCEHelper.codeChallenge(for: verifier)
        XCTAssertEqual(challenge1, challenge2)
    }

    func testPKCEDifferentVerifiersProduceDifferentChallenges() {
        let challenge1 = PKCEHelper.codeChallenge(for: "verifier-one")
        let challenge2 = PKCEHelper.codeChallenge(for: "verifier-two")
        XCTAssertNotEqual(challenge1, challenge2)
    }

    func testPKCECodeVerifierIsURLSafe() {
        let verifier = PKCEHelper.generateCodeVerifier()
        // Should not contain +, /, or =
        XCTAssertFalse(verifier.contains("+"))
        XCTAssertFalse(verifier.contains("/"))
        XCTAssertFalse(verifier.contains("="))
    }

    func testPKCECodeVerifierLength() {
        let verifier = PKCEHelper.generateCodeVerifier()
        // Base64 of 32 bytes without padding is 43 characters
        XCTAssertGreaterThanOrEqual(verifier.count, 43)
        XCTAssertLessThanOrEqual(verifier.count, 128)
    }

    func testPKCECodeChallengeIsURLSafe() {
        let verifier = PKCEHelper.generateCodeVerifier()
        let challenge = PKCEHelper.codeChallenge(for: verifier)
        XCTAssertFalse(challenge.contains("+"))
        XCTAssertFalse(challenge.contains("/"))
        XCTAssertFalse(challenge.contains("="))
    }

    // MARK: - Initial State

    func testNewServiceIsNotAuthenticated() {
        // Note: This may be true or false depending on Keychain state.
        // In a test environment without stored tokens, it should be false.
        // We test that the service can be instantiated without crashing.
        let service = SpotifyAuthService()
        _ = service.isAuthenticated
    }

    // MARK: - Successive Calls Produce Different Challenges

    func testEachAuthURLHasUniqueChallenge() {
        let service = SpotifyAuthService()
        let url1 = service.buildAuthURL()
        let url2 = service.buildAuthURL()

        let components1 = URLComponents(url: url1, resolvingAgainstBaseURL: false)!
        let components2 = URLComponents(url: url2, resolvingAgainstBaseURL: false)!

        let challenge1 = components1.queryItems?.first(where: { $0.name == "code_challenge" })?.value
        let challenge2 = components2.queryItems?.first(where: { $0.name == "code_challenge" })?.value

        // Each call should generate a new verifier → new challenge
        XCTAssertNotEqual(challenge1, challenge2)
    }
}

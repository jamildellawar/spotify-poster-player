import XCTest
@testable import Spotify_Poster_Player

final class URLSchemeParserTests: XCTestCase {

    // MARK: - Play action

    func testParsePlayURL() {
        let url = URL(string: "spotifyposter://play?id=04A1B2C3D4E5F6")!
        let action = URLSchemeParser.parse(url)
        if case .play(let tagID) = action {
            XCTAssertEqual(tagID, "04A1B2C3D4E5F6")
        } else {
            XCTFail("Expected .play action")
        }
    }

    func testParsePlayURLMissingID() {
        let url = URL(string: "spotifyposter://play")!
        let action = URLSchemeParser.parse(url)
        if case .unknown = action {
            // expected
        } else {
            XCTFail("Expected .unknown action")
        }
    }

    func testParsePlayURLEmptyID() {
        let url = URL(string: "spotifyposter://play?id=")!
        let action = URLSchemeParser.parse(url)
        if case .unknown = action {
            // expected
        } else {
            XCTFail("Expected .unknown action")
        }
    }

    // MARK: - Auth callback action

    func testParseAuthCallbackURL() {
        let url = URL(string: "spotifyposter://callback?code=AQBxyz123")!
        let action = URLSchemeParser.parse(url)
        if case .authCallback(let code) = action {
            XCTAssertEqual(code, "AQBxyz123")
        } else {
            XCTFail("Expected .authCallback action")
        }
    }

    func testParseAuthCallbackMissingCode() {
        let url = URL(string: "spotifyposter://callback")!
        let action = URLSchemeParser.parse(url)
        if case .unknown = action {
            // expected
        } else {
            XCTFail("Expected .unknown action")
        }
    }

    // MARK: - Unknown actions

    func testParseUnknownHost() {
        let url = URL(string: "spotifyposter://unknown?foo=bar")!
        let action = URLSchemeParser.parse(url)
        if case .unknown = action {
            // expected
        } else {
            XCTFail("Expected .unknown action")
        }
    }

    func testParseWrongScheme() {
        let url = URL(string: "https://play?id=AABB")!
        let action = URLSchemeParser.parse(url)
        if case .unknown = action {
            // expected
        } else {
            XCTFail("Expected .unknown action")
        }
    }
}

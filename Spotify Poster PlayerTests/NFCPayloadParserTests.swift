import XCTest
@testable import Spotify_Poster_Player

final class NFCPayloadParserTests: XCTestCase {

    // MARK: - extractTagID(from urlString:)

    func testExtractTagIDFromValidURL() {
        let result = NFCPayloadParser.extractTagID(from: "spotifyposter://play?id=04A1B2C3D4E5F6")
        XCTAssertEqual(result, "04A1B2C3D4E5F6")
    }

    func testExtractTagIDFromURLWithExtraParams() {
        let result = NFCPayloadParser.extractTagID(from: "spotifyposter://play?id=AABBCCDD&extra=value")
        XCTAssertEqual(result, "AABBCCDD")
    }

    func testExtractTagIDFromURLMissingID() {
        let result = NFCPayloadParser.extractTagID(from: "spotifyposter://play")
        XCTAssertNil(result)
    }

    func testExtractTagIDFromURLEmptyID() {
        let result = NFCPayloadParser.extractTagID(from: "spotifyposter://play?id=")
        XCTAssertNil(result)
    }

    func testExtractTagIDFromWrongScheme() {
        let result = NFCPayloadParser.extractTagID(from: "https://play?id=AABB")
        XCTAssertNil(result)
    }

    func testExtractTagIDFromWrongHost() {
        let result = NFCPayloadParser.extractTagID(from: "spotifyposter://callback?id=AABB")
        XCTAssertNil(result)
    }

    // MARK: - extractTagID(from ndefPayload:)

    func testExtractTagIDFromNDEFPayloadWithNoPrefix() {
        // Prefix code 0x00 = no prefix, followed by full URI
        let uri = "spotifyposter://play?id=04A1B2C3D4E5F6"
        var data = Data([0x00])
        data.append(uri.data(using: .utf8)!)
        let result = NFCPayloadParser.extractTagID(from: data)
        XCTAssertEqual(result, "04A1B2C3D4E5F6")
    }

    func testExtractTagIDFromNDEFPayloadTooShort() {
        let data = Data([0x00])
        let result = NFCPayloadParser.extractTagID(from: data)
        XCTAssertNil(result)
    }

    func testExtractTagIDFromEmptyPayload() {
        let data = Data()
        let result = NFCPayloadParser.extractTagID(from: data)
        XCTAssertNil(result)
    }

    // MARK: - buildNDEFURI

    func testBuildNDEFURI() {
        let uri = NFCPayloadParser.buildNDEFURI(tagID: "04A1B2C3D4E5F6")
        XCTAssertEqual(uri, "spotifyposter://play?id=04A1B2C3D4E5F6")
    }

    // MARK: - buildNDEFPayload

    func testBuildNDEFPayloadStartsWithZeroPrefixCode() {
        let payload = NFCPayloadParser.buildNDEFPayload(tagID: "AABB")
        XCTAssertEqual(payload[0], 0x00)
    }

    func testBuildNDEFPayloadContainsURI() {
        let payload = NFCPayloadParser.buildNDEFPayload(tagID: "AABB")
        let uriData = payload[1...]
        let uri = String(data: uriData, encoding: .utf8)
        XCTAssertEqual(uri, "spotifyposter://play?id=AABB")
    }

    // MARK: - Round-trip

    func testRoundTrip() {
        let originalTagID = "04A1B2C3D4E5F6"
        let payload = NFCPayloadParser.buildNDEFPayload(tagID: originalTagID)
        let extracted = NFCPayloadParser.extractTagID(from: payload)
        XCTAssertEqual(extracted, originalTagID)
    }
}

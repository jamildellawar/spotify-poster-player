import XCTest
@testable import Spotify_Poster_Player

final class KeychainServiceTests: XCTestCase {

    private let testKey = "com.test.keychainservice.testkey"

    override func tearDown() {
        try? KeychainService.delete(key: testKey)
        super.tearDown()
    }

    // MARK: - Save and Load

    func testSaveAndLoadData() throws {
        let data = "hello-keychain".data(using: .utf8)!
        try KeychainService.save(key: testKey, data: data)

        let loaded = KeychainService.load(key: testKey)
        XCTAssertEqual(loaded, data)
    }

    func testLoadNonExistentKeyReturnsNil() {
        let loaded = KeychainService.load(key: "com.test.nonexistent.key.\(UUID().uuidString)")
        XCTAssertNil(loaded)
    }

    // MARK: - Overwrite

    func testOverwriteExistingKey() throws {
        let data1 = "first-value".data(using: .utf8)!
        let data2 = "second-value".data(using: .utf8)!

        try KeychainService.save(key: testKey, data: data1)
        try KeychainService.save(key: testKey, data: data2)

        let loaded = KeychainService.load(key: testKey)
        XCTAssertEqual(loaded, data2)
    }

    // MARK: - Delete

    func testDeleteExistingKey() throws {
        let data = "to-be-deleted".data(using: .utf8)!
        try KeychainService.save(key: testKey, data: data)

        try KeychainService.delete(key: testKey)

        let loaded = KeychainService.load(key: testKey)
        XCTAssertNil(loaded)
    }

    func testDeleteNonExistentKeyDoesNotThrow() throws {
        // Deleting a key that doesn't exist should not throw (errSecItemNotFound is handled)
        XCTAssertNoThrow(try KeychainService.delete(key: "com.test.nonexistent.\(UUID().uuidString)"))
    }

    // MARK: - Data Integrity

    func testSaveLargeData() throws {
        // Save a larger chunk of data (simulating a token JSON)
        let token = SpotifyToken(
            accessToken: "BQD_very_long_access_token_string_here_1234567890",
            refreshToken: "AQC_refresh_token_string",
            expiresIn: 3600,
            tokenType: "Bearer",
            scope: "user-read-playback-state user-modify-playback-state"
        )
        let data = try JSONEncoder().encode(token)

        try KeychainService.save(key: testKey, data: data)

        let loaded = KeychainService.load(key: testKey)
        XCTAssertNotNil(loaded)

        let decoded = try JSONDecoder().decode(SpotifyToken.self, from: loaded!)
        XCTAssertEqual(decoded.accessToken, token.accessToken)
        XCTAssertEqual(decoded.refreshToken, token.refreshToken)
        XCTAssertEqual(decoded.expiresIn, token.expiresIn)
    }

    func testSaveEmptyData() throws {
        let data = Data()
        try KeychainService.save(key: testKey, data: data)

        let loaded = KeychainService.load(key: testKey)
        XCTAssertEqual(loaded, data)
    }
}

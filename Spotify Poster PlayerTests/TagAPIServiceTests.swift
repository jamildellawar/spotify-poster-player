import XCTest
@testable import Spotify_Poster_Player

final class TagAPIServiceTests: XCTestCase {

    override func tearDown() {
        MockURLProtocol.handler = nil
        super.tearDown()
    }

    // MARK: - TagMapping Encoding/Decoding

    func testTagMappingEncodeDecode() throws {
        let mapping = TagMapping(
            tagId: "04A1B2C3D4E5F6",
            albumUri: "spotify:album:4aawyAB9vmqN3uQ7FjRGTy",
            albumName: "Test Album",
            artistName: "Test Artist"
        )

        let data = try JSONEncoder().encode(mapping)
        let decoded = try JSONDecoder().decode(TagMapping.self, from: data)

        XCTAssertEqual(decoded.tagId, mapping.tagId)
        XCTAssertEqual(decoded.albumUri, mapping.albumUri)
        XCTAssertEqual(decoded.albumName, mapping.albumName)
        XCTAssertEqual(decoded.artistName, mapping.artistName)
    }

    func testTagMappingDecodesFromJSON() throws {
        let json = """
        {
            "tagId": "AABBCCDD",
            "albumUri": "spotify:album:123",
            "albumName": "My Album",
            "artistName": "My Artist"
        }
        """.data(using: .utf8)!

        let mapping = try JSONDecoder().decode(TagMapping.self, from: json)
        XCTAssertEqual(mapping.tagId, "AABBCCDD")
        XCTAssertEqual(mapping.albumUri, "spotify:album:123")
        XCTAssertEqual(mapping.albumName, "My Album")
        XCTAssertEqual(mapping.artistName, "My Artist")
    }

    // MARK: - Request Construction

    func testLookupTagRequestConstruction() async throws {
        let service = makeServiceWithMock()

        MockURLProtocol.handler = { request in
            XCTAssertEqual(request.httpMethod, "GET")
            XCTAssertTrue(request.url!.absoluteString.hasSuffix("/tags/AABBCCDD"))
            XCTAssertEqual(request.value(forHTTPHeaderField: "x-api-key"), TagAPIService.apiKey)
            XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")

            let response = HTTPURLResponse(url: request.url!, statusCode: 404, httpVersion: nil, headerFields: nil)!
            return (Data(), response)
        }

        let result = try await service.lookupTag(tagId: "AABBCCDD")
        XCTAssertNil(result)
    }

    func testLookupTagReturnsMapping() async throws {
        let service = makeServiceWithMock()

        let mappingJSON = """
        {"tagId":"AABB","albumUri":"spotify:album:123","albumName":"Album","artistName":"Artist"}
        """.data(using: .utf8)!

        MockURLProtocol.handler = { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (mappingJSON, response)
        }

        let result = try await service.lookupTag(tagId: "AABB")
        XCTAssertNotNil(result)
        XCTAssertEqual(result?.tagId, "AABB")
        XCTAssertEqual(result?.albumUri, "spotify:album:123")
    }

    func testSaveTagRequestConstruction() async throws {
        let service = makeServiceWithMock()

        let mapping = TagMapping(
            tagId: "AABB",
            albumUri: "spotify:album:123",
            albumName: "Album",
            artistName: "Artist"
        )

        MockURLProtocol.handler = { request in
            XCTAssertEqual(request.httpMethod, "PUT")
            XCTAssertTrue(request.url!.absoluteString.hasSuffix("/tags/AABB"))
            XCTAssertEqual(request.value(forHTTPHeaderField: "x-api-key"), TagAPIService.apiKey)

            if let body = request.httpBody ?? request.httpBodyStream.flatMap({ stream in
                stream.open()
                var data = Data()
                let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 1024)
                defer { buffer.deallocate() }
                while stream.hasBytesAvailable {
                    let count = stream.read(buffer, maxLength: 1024)
                    if count > 0 { data.append(buffer, count: count) }
                }
                stream.close()
                return data
            }) {
                let decoded = try? JSONDecoder().decode(TagMapping.self, from: body)
                XCTAssertEqual(decoded?.tagId, "AABB")
                XCTAssertEqual(decoded?.albumUri, "spotify:album:123")
            }

            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (Data(), response)
        }

        try await service.saveTag(mapping)
    }

    func testDeleteTagRequestConstruction() async throws {
        let service = makeServiceWithMock()

        MockURLProtocol.handler = { request in
            XCTAssertEqual(request.httpMethod, "DELETE")
            XCTAssertTrue(request.url!.absoluteString.hasSuffix("/tags/AABB"))
            XCTAssertEqual(request.value(forHTTPHeaderField: "x-api-key"), TagAPIService.apiKey)

            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (Data(), response)
        }

        try await service.deleteTag(tagId: "AABB")
    }

    // MARK: - Error Handling

    func testLookupTagThrowsOnServerError() async {
        let service = makeServiceWithMock()

        MockURLProtocol.handler = { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 500, httpVersion: nil, headerFields: nil)!
            return (Data(), response)
        }

        do {
            _ = try await service.lookupTag(tagId: "AABB")
            XCTFail("Expected error to be thrown")
        } catch {
            // Expected: server error should throw
        }
    }

    func testSaveTagThrowsOnServerError() async {
        let service = makeServiceWithMock()

        let mapping = TagMapping(tagId: "AABB", albumUri: "spotify:album:123", albumName: "A", artistName: "B")

        MockURLProtocol.handler = { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 500, httpVersion: nil, headerFields: nil)!
            return (Data(), response)
        }

        do {
            try await service.saveTag(mapping)
            XCTFail("Expected error to be thrown")
        } catch {
            // Expected: server error should throw
        }
    }

    func testDeleteTagThrowsOnServerError() async {
        let service = makeServiceWithMock()

        MockURLProtocol.handler = { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 500, httpVersion: nil, headerFields: nil)!
            return (Data(), response)
        }

        do {
            try await service.deleteTag(tagId: "AABB")
            XCTFail("Expected error to be thrown")
        } catch {
            // Expected
        }
    }

    // MARK: - Helpers

    private func makeServiceWithMock() -> TagAPIService {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: config)
        return TagAPIService(session: session)
    }
}

// MARK: - Mock URL Protocol

private final class MockURLProtocol: URLProtocol {
    nonisolated(unsafe) static var handler: ((URLRequest) throws -> (Data, HTTPURLResponse))?

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocolDidFinishLoading(self)
            return
        }

        do {
            let (data, response) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

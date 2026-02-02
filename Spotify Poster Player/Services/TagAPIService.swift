import Foundation

@Observable
final class TagAPIService {

    // MARK: - Configuration
    static let baseURL = Secrets.tagAPIBaseURL
    static let apiKey = Secrets.tagAPIKey

    enum APIError: LocalizedError {
        case invalidURL
        case requestFailed(Int)
        case decodingFailed
        case networkError(Error)

        var errorDescription: String? {
            switch self {
            case .invalidURL: "Invalid API URL."
            case .requestFailed(let code): "API request failed with status \(code)."
            case .decodingFailed: "Failed to decode API response."
            case .networkError(let error): "Network error: \(error.localizedDescription)"
            }
        }
    }

    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    // MARK: - Tag Operations

    func listTags() async throws -> [TagMapping] {
        var allTags: [TagMapping] = []
        var startKey: String?

        repeat {
            var path = "/tags?limit=50"
            if let key = startKey {
                path += "&startKey=\(key)"
            }
            let request = try buildRequest(path: path, method: "GET")
            let (data, response) = try await session.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse,
                  httpResponse.statusCode == 200
            else {
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                throw APIError.requestFailed(code)
            }

            let page = try JSONDecoder().decode(TagListResponse.self, from: data)
            allTags.append(contentsOf: page.tags)
            startKey = page.nextKey
        } while startKey != nil

        return allTags
    }

    private struct TagListResponse: Decodable {
        let tags: [TagMapping]
        let nextKey: String?
    }

    func lookupTag(tagId: String) async throws -> TagMapping? {
        let request = try buildRequest(path: "/tags/\(tagId)", method: "GET")
        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.requestFailed(0)
        }

        if httpResponse.statusCode == 404 {
            return nil
        }

        guard httpResponse.statusCode == 200 else {
            throw APIError.requestFailed(httpResponse.statusCode)
        }

        return try JSONDecoder().decode(TagMapping.self, from: data)
    }

    func saveTag(_ mapping: TagMapping) async throws {
        var request = try buildRequest(path: "/tags/\(mapping.tagId)", method: "PUT")
        request.httpBody = try JSONEncoder().encode(mapping)

        let (_, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode)
        else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            throw APIError.requestFailed(code)
        }
    }

    func deleteTag(tagId: String) async throws {
        let request = try buildRequest(path: "/tags/\(tagId)", method: "DELETE")
        let (_, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode)
        else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            throw APIError.requestFailed(code)
        }
    }

    // MARK: - Private

    private func buildRequest(path: String, method: String) throws -> URLRequest {
        guard let url = URL(string: Self.baseURL + path) else {
            throw APIError.invalidURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(Self.apiKey, forHTTPHeaderField: "x-api-key")
        return request
    }
}

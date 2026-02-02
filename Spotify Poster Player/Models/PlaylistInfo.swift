import Foundation

struct PlaylistInfo: Codable, Identifiable {
    let id: String
    let name: String
    let owner: PlaylistOwner
    let images: [PlaylistImage]
    let uri: String

    enum CodingKeys: String, CodingKey {
        case id, name, owner, images, uri
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        owner = try container.decode(PlaylistOwner.self, forKey: .owner)
        // Spotify can return null for images on some playlists
        images = (try? container.decode([PlaylistImage].self, forKey: .images)) ?? []
        uri = try container.decode(String.self, forKey: .uri)
    }

    var ownerName: String {
        owner.displayName ?? owner.id
    }

    var largestImageURL: URL? {
        images.first.flatMap { URL(string: $0.url) }
    }

    var smallestImageURL: URL? {
        images.last.flatMap { URL(string: $0.url) }
    }
}

struct PlaylistOwner: Codable {
    let displayName: String?
    let id: String

    enum CodingKeys: String, CodingKey {
        case displayName = "display_name"
        case id
    }
}

struct PlaylistImage: Codable {
    let url: String
    let height: Int?
    let width: Int?
}

// MARK: - Search Response Wrappers

struct PlaylistSearchResponse: Codable {
    let playlists: PlaylistSearchPage
}

struct PlaylistSearchPage: Codable {
    let items: [PlaylistInfo]

    enum CodingKeys: String, CodingKey { case items }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // Spotify can return null entries in the items array for unavailable playlists
        let optionalItems = try container.decode([SafeDecodable<PlaylistInfo>].self, forKey: .items)
        items = optionalItems.compactMap(\.value)
    }
}

/// Wrapper that silently skips null or malformed entries during array decoding.
struct SafeDecodable<T: Decodable>: Decodable {
    let value: T?

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        value = container.decodeNil() ? nil : try? container.decode(T.self)
    }
}

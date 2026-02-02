import Foundation

struct AlbumInfo: Codable, Identifiable {
    let id: String
    let name: String
    let artists: [Artist]
    let images: [AlbumImage]
    let uri: String

    var artistName: String {
        artists.map(\.name).joined(separator: ", ")
    }

    var largestImageURL: URL? {
        images.first.flatMap { URL(string: $0.url) }
    }

    var smallestImageURL: URL? {
        images.last.flatMap { URL(string: $0.url) }
    }

    struct Artist: Codable {
        let id: String
        let name: String
    }

    struct AlbumImage: Codable {
        let url: String
        let height: Int?
        let width: Int?
    }
}

// MARK: - Search Response Wrappers

struct AlbumSearchResponse: Codable {
    let albums: AlbumSearchPage
}

struct AlbumSearchPage: Codable {
    let items: [AlbumInfo]
}

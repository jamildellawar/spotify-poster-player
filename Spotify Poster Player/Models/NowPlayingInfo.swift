import Foundation

// MARK: - API Response Types

struct NowPlayingResponse: Codable {
    let isPlaying: Bool
    let item: TrackItem?

    enum CodingKeys: String, CodingKey {
        case isPlaying = "is_playing"
        case item
    }
}

struct TrackItem: Codable {
    let name: String
    let artists: [AlbumInfo.Artist]
    let album: TrackAlbum
}

struct TrackAlbum: Codable {
    let name: String
    let images: [AlbumInfo.AlbumImage]

    var largestImageURL: URL? {
        images.first.flatMap { URL(string: $0.url) }
    }
}

// MARK: - View Layer Model

struct NowPlayingInfo: Equatable {
    let songName: String
    let artistName: String
    let albumName: String
    let albumImageURL: URL?
    var isPlaying: Bool
}

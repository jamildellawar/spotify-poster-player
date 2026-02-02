import Foundation

@Observable
final class SpotifyPlaybackService {

    private(set) var devices: [PlayerDevice] = []
    var selectedDeviceID: String? {
        didSet {
            if let id = selectedDeviceID {
                UserDefaults.standard.set(id, forKey: "selectedSpotifyDeviceID")
            }
        }
    }

    private let authService: SpotifyAuthService
    private let session: URLSession

    init(authService: SpotifyAuthService, session: URLSession = .shared) {
        self.authService = authService
        self.session = session
        self.selectedDeviceID = UserDefaults.standard.string(forKey: "selectedSpotifyDeviceID")
    }

    // MARK: - Devices

    func fetchDevices() async throws {
        let request = try await buildRequest(path: "/me/player/devices", method: "GET")
        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200
        else {
            throw PlaybackError.fetchDevicesFailed
        }

        let decoded = try JSONDecoder().decode(DevicesResponse.self, from: data)
        devices = decoded.devices

        // If no selected device, pick the active one
        if selectedDeviceID == nil {
            selectedDeviceID = devices.first(where: \.isActive)?.id ?? devices.first?.id
        }
    }

    // MARK: - Playback

    func playAlbum(uri: String, onDeviceID: String? = nil) async throws {
        let deviceID = onDeviceID ?? selectedDeviceID

        // Turn off shuffle so the album plays in order
        try? await setShuffle(enabled: false, onDeviceID: deviceID)

        var path = "/me/player/play"
        if let deviceID {
            path += "?device_id=\(deviceID)"
        }

        var request = try await buildRequest(path: path, method: "PUT")

        let body: [String: Any] = ["context_uri": uri]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (_, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw PlaybackError.playFailed
        }

        switch httpResponse.statusCode {
        case 204: return // success
        case 404: throw PlaybackError.noActiveDevice
        case 403: throw PlaybackError.premiumRequired
        default: throw PlaybackError.playFailed
        }
    }

    func setShuffle(enabled: Bool, onDeviceID: String? = nil) async throws {
        let deviceID = onDeviceID ?? selectedDeviceID
        var path = "/me/player/shuffle?state=\(enabled)"
        if let deviceID {
            path += "&device_id=\(deviceID)"
        }
        let request = try await buildRequest(path: path, method: "PUT")
        let (_, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              (200...204).contains(httpResponse.statusCode)
        else {
            throw PlaybackError.playFailed
        }
    }

    // MARK: - Playback Controls

    func resume() async throws {
        var path = "/me/player/play"
        if let deviceID = selectedDeviceID {
            path += "?device_id=\(deviceID)"
        }
        let request = try await buildRequest(path: path, method: "PUT")
        let (_, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              (200...204).contains(httpResponse.statusCode)
        else {
            throw PlaybackError.playFailed
        }
    }

    func pause() async throws {
        var path = "/me/player/pause"
        if let deviceID = selectedDeviceID {
            path += "?device_id=\(deviceID)"
        }
        let request = try await buildRequest(path: path, method: "PUT")
        let (_, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              (200...204).contains(httpResponse.statusCode)
        else {
            throw PlaybackError.playFailed
        }
    }

    func skipToNext() async throws {
        var path = "/me/player/next"
        if let deviceID = selectedDeviceID {
            path += "?device_id=\(deviceID)"
        }
        let request = try await buildRequest(path: path, method: "POST")
        let (_, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              (200...204).contains(httpResponse.statusCode)
        else {
            throw PlaybackError.playFailed
        }
    }

    func skipToPrevious() async throws {
        var path = "/me/player/previous"
        if let deviceID = selectedDeviceID {
            path += "?device_id=\(deviceID)"
        }
        let request = try await buildRequest(path: path, method: "POST")
        let (_, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              (200...204).contains(httpResponse.statusCode)
        else {
            throw PlaybackError.playFailed
        }
    }

    // MARK: - Now Playing

    func fetchNowPlaying() async -> NowPlayingInfo? {
        guard let request = try? await buildRequest(path: "/me/player/currently-playing", method: "GET") else {
            return nil
        }

        guard let (data, response) = try? await session.data(for: request),
              let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200,
              !data.isEmpty
        else {
            return nil
        }

        guard let decoded = try? JSONDecoder().decode(NowPlayingResponse.self, from: data),
              let track = decoded.item
        else {
            return nil
        }

        return NowPlayingInfo(
            songName: track.name,
            artistName: track.artists.map(\.name).joined(separator: ", "),
            albumName: track.album.name,
            albumImageURL: track.album.largestImageURL,
            isPlaying: decoded.isPlaying
        )
    }

    // MARK: - Album Search

    func searchAlbums(query: String) async throws -> [AlbumInfo] {
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            throw PlaybackError.searchFailed
        }
        let request = try await buildRequest(path: "/search?q=\(encoded)&type=album&limit=10", method: "GET")
        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200
        else {
            throw PlaybackError.searchFailed
        }

        let decoded = try JSONDecoder().decode(AlbumSearchResponse.self, from: data)
        return decoded.albums.items
    }

    // MARK: - Playlist Search

    func searchPlaylists(query: String) async throws -> [PlaylistInfo] {
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            throw PlaybackError.searchFailed
        }
        let request = try await buildRequest(path: "/search?q=\(encoded)&type=playlist&limit=10", method: "GET")
        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200
        else {
            throw PlaybackError.searchFailed
        }

        let decoded = try JSONDecoder().decode(PlaylistSearchResponse.self, from: data)
        return decoded.playlists.items
    }

    // MARK: - Album Info

    func fetchAlbumInfo(albumID: String) async throws -> AlbumInfo {
        let request = try await buildRequest(path: "/albums/\(albumID)", method: "GET")
        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200
        else {
            throw PlaybackError.albumNotFound
        }

        return try JSONDecoder().decode(AlbumInfo.self, from: data)
    }

    // MARK: - Playlist Info

    func fetchPlaylistInfo(playlistID: String) async throws -> PlaylistInfo {
        let request = try await buildRequest(path: "/playlists/\(playlistID)?fields=id,name,owner,images,uri", method: "GET")
        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200
        else {
            throw PlaybackError.playlistNotFound
        }

        return try JSONDecoder().decode(PlaylistInfo.self, from: data)
    }

    // MARK: - URI Helpers

    /// Extract the album ID from a Spotify URI like `spotify:album:4aawyAB9...`
    static func albumID(from uri: String) -> String? {
        let parts = uri.split(separator: ":")
        guard parts.count == 3, parts[0] == "spotify", parts[1] == "album" else { return nil }
        return String(parts[2])
    }

    /// Extract album ID from a Spotify web URL like `https://open.spotify.com/album/4aawyAB9...`
    static func albumID(fromURL urlString: String) -> String? {
        guard let url = URL(string: urlString),
              url.host == "open.spotify.com",
              url.pathComponents.count >= 3,
              url.pathComponents[1] == "album"
        else { return nil }
        return url.pathComponents[2].components(separatedBy: "?").first
    }

    /// Extract playlist ID from a Spotify URI like `spotify:playlist:37i9dQ...`
    static func playlistID(from uri: String) -> String? {
        let parts = uri.split(separator: ":")
        guard parts.count == 3, parts[0] == "spotify", parts[1] == "playlist" else { return nil }
        return String(parts[2])
    }

    /// Extract playlist ID from a Spotify web URL like `https://open.spotify.com/playlist/37i9dQ...`
    static func playlistID(fromURL urlString: String) -> String? {
        guard let url = URL(string: urlString),
              url.host == "open.spotify.com",
              url.pathComponents.count >= 3,
              url.pathComponents[1] == "playlist"
        else { return nil }
        return url.pathComponents[2].components(separatedBy: "?").first
    }

    /// Check if a URI is a playlist URI
    static func isPlaylist(_ uri: String) -> Bool {
        uri.hasPrefix("spotify:playlist:")
    }

    /// Convert a Spotify album or playlist URL/URI to a canonical Spotify URI.
    static func spotifyURI(from input: String) -> String? {
        // Already a URI
        if input.hasPrefix("spotify:album:") || input.hasPrefix("spotify:playlist:") {
            return input
        }
        // Album web URL
        if let albumID = albumID(fromURL: input) {
            return "spotify:album:\(albumID)"
        }
        // Playlist web URL
        if let playlistID = playlistID(fromURL: input) {
            return "spotify:playlist:\(playlistID)"
        }
        return nil
    }

    // MARK: - Private

    private func buildRequest(path: String, method: String) async throws -> URLRequest {
        let token = try await authService.validAccessToken()
        guard let url = URL(string: SpotifyConstants.apiBaseURL + path) else {
            throw PlaybackError.invalidURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        return request
    }
}

enum PlaybackError: LocalizedError {
    case fetchDevicesFailed
    case noActiveDevice
    case premiumRequired
    case playFailed
    case albumNotFound
    case playlistNotFound
    case invalidURL
    case searchFailed

    var errorDescription: String? {
        switch self {
        case .fetchDevicesFailed: "Failed to fetch Spotify devices."
        case .noActiveDevice: "No active Spotify device found. Open Spotify on a device first."
        case .premiumRequired: "Spotify Premium is required for playback control."
        case .playFailed: "Failed to start playback."
        case .albumNotFound: "Album not found on Spotify."
        case .playlistNotFound: "Playlist not found on Spotify."
        case .invalidURL: "Invalid Spotify API URL."
        case .searchFailed: "Search failed."
        }
    }
}

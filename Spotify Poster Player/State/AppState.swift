import Foundation
import SwiftUI
import UIKit

@Observable
final class AppState {

    let authService = SpotifyAuthService()
    let nfcService = NFCService()
    let tagAPIService = TagAPIService()
    let tagCacheService = TagCacheService()
    private(set) var playbackService: SpotifyPlaybackService!

    // UI state
    var currentAlbum: AlbumInfo?
    var nowPlaying: NowPlayingInfo?
    var isLoading = false
    var errorMessage: String?
    var showNowPlaying = false
    var showDevicePicker = false
    var pendingTagID: String?

    private var pollingTask: Task<Void, Never>?

    init() {
        playbackService = SpotifyPlaybackService(authService: authService)
    }

    // MARK: - URL Routing

    func handleIncomingURL(_ url: URL) {
        let action = URLSchemeParser.parse(url)
        switch action {
        case .play(let tagID):
            Task { await handlePlayRequest(tagID: tagID) }
        case .authCallback:
            Task {
                try? await authService.handleCallback(url: url)
            }
        case .scan:
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(500))
                nfcService.scanForPlayback()
            }
        case .unknown:
            break
        }
    }

    // MARK: - Play Flow

    @MainActor
    func handlePlayRequest(tagID: String) async {
        guard authService.isAuthenticated else {
            pendingTagID = tagID
            return
        }

        isLoading = true
        errorMessage = nil

        do {
            // Cache-first lookup
            let mapping: TagMapping
            if let cached = tagCacheService.lookup(tagId: tagID) {
                mapping = cached
            } else if let remote = try await tagAPIService.lookupTag(tagId: tagID) {
                tagCacheService.cacheTag(remote)
                mapping = remote
            } else {
                errorMessage = "This tag hasn't been set up yet. Use 'Set Up New Tag' to link it to an album."
                isLoading = false
                return
            }

            // Fetch album/playlist info for display
            if let albumID = SpotifyPlaybackService.albumID(from: mapping.albumUri) {
                currentAlbum = try? await playbackService.fetchAlbumInfo(albumID: albumID)
            } else if let playlistID = SpotifyPlaybackService.playlistID(from: mapping.albumUri) {
                if let playlist = try? await playbackService.fetchPlaylistInfo(playlistID: playlistID) {
                    currentAlbum = AlbumInfo(
                        id: playlist.id,
                        name: playlist.name,
                        artists: [AlbumInfo.Artist(id: playlist.owner.id, name: playlist.ownerName)],
                        images: playlist.images.map { AlbumInfo.AlbumImage(url: $0.url, height: $0.height, width: $0.width) },
                        uri: playlist.uri
                    )
                }
            }

            // Start playback
            do {
                try await playbackService.playAlbum(uri: mapping.albumUri)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                showNowPlaying = true
            } catch PlaybackError.noActiveDevice {
                try? await playbackService.fetchDevices()
                if playbackService.devices.isEmpty {
                    errorMessage = "No Spotify devices found. Open Spotify on a device first."
                } else if playbackService.devices.count == 1 {
                    // Auto-select the only available device
                    let device = playbackService.devices[0]
                    playbackService.selectedDeviceID = device.id
                    try await playbackService.playAlbum(uri: mapping.albumUri, onDeviceID: device.id)
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    showNowPlaying = true
                } else {
                    showDevicePicker = true
                }
            }
        } catch let error as AuthError where error == .notAuthenticated || error == .noRefreshToken || error == .tokenRefreshFailed {
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            errorMessage = "Your Spotify session has expired. Please log in again."
            authService.logout()
        } catch let urlError as URLError where urlError.code == .notConnectedToInternet || urlError.code == .networkConnectionLost {
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            errorMessage = "No internet connection. Please check your network and try again."
        } catch {
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            errorMessage = error.localizedDescription
        }

        isLoading = false
    }

    // MARK: - Tag Setup

    @MainActor
    func handleTagSetup(uid: String, albumLink: String, albumName: String, artistName: String) async throws {
        guard let albumUri = SpotifyPlaybackService.spotifyURI(from: albumLink) else {
            throw SetupError.invalidAlbumLink
        }

        let mapping = TagMapping(
            tagId: uid,
            albumUri: albumUri,
            albumName: albumName,
            artistName: artistName
        )

        try await tagAPIService.saveTag(mapping)
        tagCacheService.cacheTag(mapping)
    }

    // MARK: - Device Selection

    @MainActor
    func playOnDevice(_ deviceID: String) async {
        guard let tagID = pendingTagID ?? nfcService.lastScanResult?.tagID else { return }

        playbackService.selectedDeviceID = deviceID
        showDevicePicker = false

        isLoading = true
        do {
            let mapping: TagMapping?
            if let cached = tagCacheService.lookup(tagId: tagID) {
                mapping = cached
            } else {
                mapping = try await tagAPIService.lookupTag(tagId: tagID)
                if let mapping { tagCacheService.cacheTag(mapping) }
            }
            if let mapping {
                try await playbackService.playAlbum(uri: mapping.albumUri, onDeviceID: deviceID)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                showNowPlaying = true
            }
        } catch {
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    // MARK: - Tag Deletion

    @MainActor
    func deleteTag(tagId: String) async throws {
        try await tagAPIService.deleteTag(tagId: tagId)
        tagCacheService.removeTag(tagId: tagId)
    }

    // MARK: - Now Playing Polling

    func startPolling() {
        stopPolling()
        pollingTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                if let self, self.authService.isAuthenticated {
                    let info = await self.playbackService.fetchNowPlaying()
                    if !Task.isCancelled {
                        self.nowPlaying = info
                    }
                }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    func stopPolling() {
        pollingTask?.cancel()
        pollingTask = nil
    }

    // MARK: - Resume Pending Play

    func resumePendingPlayIfNeeded() async {
        guard let tagID = pendingTagID else { return }
        pendingTagID = nil
        await handlePlayRequest(tagID: tagID)
    }
}

enum SetupError: LocalizedError {
    case invalidAlbumLink

    var errorDescription: String? {
        switch self {
        case .invalidAlbumLink:
            "Invalid Spotify link. Use a Spotify album or playlist URL or URI (e.g., https://open.spotify.com/album/... or spotify:playlist:...)."
        }
    }
}

import Foundation

enum SpotifyConstants {
    static let clientID = Secrets.spotifyClientID

    static let redirectURI = "spotifyposter://callback"
    static let urlScheme = "spotifyposter"

    static let authorizationEndpoint = "https://accounts.spotify.com/authorize"
    static let tokenEndpoint = "https://accounts.spotify.com/api/token"
    static let apiBaseURL = "https://api.spotify.com/v1"

    static let scopes = [
        "user-read-playback-state",
        "user-modify-playback-state",
        "user-read-currently-playing"
    ].joined(separator: " ")
}

import Foundation

enum Secrets {
    private static let values: [String: String] = {
        guard let url = Bundle.main.url(forResource: "Secrets", withExtension: "plist"),
              let data = try? Data(contentsOf: url),
              let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String]
        else {
            fatalError("Missing Secrets.plist — copy Secrets.example.plist to Secrets.plist and fill in your values.")
        }
        return dict
    }()

    static var spotifyClientID: String { values["SPOTIFY_CLIENT_ID"] ?? "" }
    static var tagAPIBaseURL: String { values["TAG_API_BASE_URL"] ?? "" }
    static var tagAPIKey: String { values["TAG_API_KEY"] ?? "" }
}

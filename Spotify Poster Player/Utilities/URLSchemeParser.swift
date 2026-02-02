import Foundation

enum URLSchemeAction {
    case play(tagID: String)
    case authCallback(code: String)
    case scan
    case unknown
}

enum URLSchemeParser {

    static func parse(_ url: URL) -> URLSchemeAction {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme == SpotifyConstants.urlScheme
        else {
            return .unknown
        }

        switch components.host {
        case "play":
            if let tagID = components.queryItems?.first(where: { $0.name == "id" })?.value,
               !tagID.isEmpty {
                return .play(tagID: tagID)
            }
            return .unknown

        case "callback":
            if let code = components.queryItems?.first(where: { $0.name == "code" })?.value,
               !code.isEmpty {
                return .authCallback(code: code)
            }
            return .unknown

        case "scan":
            return .scan

        default:
            return .unknown
        }
    }
}

import Foundation

enum NFCPayloadParser {

    // NDEF URI record prefix codes (NFC Forum URI Record Type Definition)
    private static let uriPrefixes: [UInt8: String] = [
        0x00: "",
        0x01: "http://www.",
        0x02: "https://www.",
        0x03: "http://",
        0x04: "https://",
        0x05: "tel:",
        0x06: "mailto:",
        0x07: "ftp://anonymous:anonymous@",
        0x08: "ftp://ftp.",
        0x09: "ftps://",
        0x0A: "sftp://",
        0x0B: "smb://",
        0x0C: "nfs://",
        0x0D: "ftp://",
        0x0E: "dav://",
        0x0F: "news:",
        0x10: "telnet://",
        0x11: "imap:",
        0x12: "rtsp://",
        0x13: "urn:",
        0x14: "pop:",
        0x15: "sip:",
        0x16: "sips:",
        0x17: "tftp:",
        0x18: "btspp://",
        0x19: "btl2cap://",
        0x1A: "btgoep://",
        0x1B: "tcpobex://",
        0x1C: "irdaobex://",
        0x1D: "file://",
        0x1E: "urn:epc:id:",
        0x1F: "urn:epc:tag:",
        0x20: "urn:epc:pat:",
        0x21: "urn:epc:raw:",
        0x22: "urn:epc:",
        0x23: "urn:nfc:",
    ]

    /// Extract a tag ID from raw NDEF URI record payload data.
    /// The payload format is: [prefix_code_byte][URI_string_bytes]
    static func extractTagID(from ndefPayload: Data) -> String? {
        guard ndefPayload.count >= 2 else { return nil }

        let prefixCode = ndefPayload[ndefPayload.startIndex]
        let prefix = uriPrefixes[prefixCode] ?? ""

        let uriData = ndefPayload[ndefPayload.startIndex.advanced(by: 1)...]
        guard let uriSuffix = String(data: uriData, encoding: .utf8) else { return nil }

        let fullURI = prefix + uriSuffix
        return extractTagID(from: fullURI)
    }

    /// Extract the tag ID from a `spotifyposter://play?id=XXX` URL string.
    static func extractTagID(from urlString: String) -> String? {
        guard let components = URLComponents(string: urlString),
              components.scheme == SpotifyConstants.urlScheme,
              components.host == "play",
              let tagID = components.queryItems?.first(where: { $0.name == "id" })?.value,
              !tagID.isEmpty
        else {
            return nil
        }
        return tagID
    }

    /// Build the NDEF URI string for a given tag ID.
    static func buildNDEFURI(tagID: String) -> String {
        "spotifyposter://play?id=\(tagID)"
    }

    /// Build NDEF URI record payload data (prefix code 0x00 = no prefix, full URI).
    static func buildNDEFPayload(tagID: String) -> Data {
        let uri = buildNDEFURI(tagID: tagID)
        var data = Data([0x00]) // prefix code: none
        data.append(uri.data(using: .utf8)!)
        return data
    }
}

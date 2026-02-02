import Foundation

struct PlayerDevice: Codable, Identifiable {
    let id: String
    let name: String
    let type: String
    let isActive: Bool
    let isRestricted: Bool
    let volumePercent: Int?

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case type
        case isActive = "is_active"
        case isRestricted = "is_restricted"
        case volumePercent = "volume_percent"
    }
}

struct DevicesResponse: Codable {
    let devices: [PlayerDevice]
}

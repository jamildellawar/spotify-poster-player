import Foundation

struct TagDiagnosticResult {
    var uid: String = ""
    var uidLength: Int = 0
    var technology: String = ""
    var tagFamily: String?
    var memorySize: Int?
    var ndefStatus: String?
    var ndefCapacity: Int = 0
    var isWritable: Bool?
    var ndefRecords: [DiagnosticNDEFRecord] = []
    var extraInfo: [String] = []

    var isNTAG215: Bool {
        tagFamily?.contains("NTAG215") == true
    }

    var isNFCCompatible: Bool {
        technology.contains("14443") || technology.contains("NFC-A")
    }

    var summary: String {
        if isNTAG215 {
            return "This is an NTAG215 — perfect for this app."
        } else if isNFCCompatible, isWritable == true {
            return "This tag is NFC compatible and writable. It should work."
        } else if isNFCCompatible, isWritable == false {
            return "This tag is NFC compatible but not writable (or not NDEF formatted)."
        } else if technology.contains("15693") {
            return "This is an RFID tag (ISO 15693), not NFC. iPhones can detect it but it won't work for background tag reading."
        } else {
            return "Tag detected, but compatibility with this app is uncertain."
        }
    }
}

struct DiagnosticNDEFRecord {
    var typeNameFormat: String = ""
    var type: String = ""
    var recordType: String = ""
    var content: String = ""
    var payloadLength: Int = 0
}

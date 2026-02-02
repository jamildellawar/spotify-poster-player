import Foundation
import CoreNFC

struct ScanResult: Equatable {
    let id = UUID()
    let tagID: String
}

@Observable
final class NFCService: NSObject {

    // Published results
    var lastScanResult: ScanResult?
    var lastDetectedUID: String?
    var lastWriteSuccess: Bool?
    var errorMessage: String?
    var isScanning = false

    // Internal state
    private var ndefSession: NFCNDEFReaderSession?
    private var tagSession: NFCTagReaderSession?
    private var writePayload: NFCNDEFPayload?
    private var pendingWriteUID: String?
    private var mode: ScanMode = .readNDEF

    // Diagnostic results
    var diagnosticResult: TagDiagnosticResult?

    private enum ScanMode {
        case readNDEF
        case readUID
        case writeNDEF
        case diagnose
    }

    // MARK: - Public API

    /// Read NDEF data from a tag (extracts tag ID from the URI).
    func scanForPlayback() {
        guard NFCNDEFReaderSession.readingAvailable else {
            errorMessage = "NFC is not available on this device."
            return
        }
        mode = .readNDEF
        lastScanResult = nil
        errorMessage = nil
        ndefSession = NFCNDEFReaderSession(delegate: self, queue: nil, invalidateAfterFirstRead: true)
        ndefSession?.alertMessage = "Hold your iPhone near the album poster."
        ndefSession?.begin()
        isScanning = true
    }

    /// Read the factory UID from an NFC tag (for setup).
    func scanForUID() {
        guard NFCTagReaderSession.readingAvailable else {
            errorMessage = "NFC is not available on this device."
            return
        }
        mode = .readUID
        lastDetectedUID = nil
        errorMessage = nil
        tagSession = NFCTagReaderSession(pollingOption: .iso14443, delegate: self, queue: nil)
        tagSession?.alertMessage = "Hold your iPhone near the NFC tag to read its ID."
        tagSession?.begin()
        isScanning = true
    }

    /// Write an NDEF URI record to a tag.
    func writeTag(uid: String) {
        guard NFCNDEFReaderSession.readingAvailable else {
            errorMessage = "NFC is not available on this device."
            return
        }
        mode = .writeNDEF
        lastWriteSuccess = nil
        errorMessage = nil
        pendingWriteUID = uid

        let uriString = NFCPayloadParser.buildNDEFURI(tagID: uid)
        writePayload = NFCNDEFPayload.wellKnownTypeURIPayload(string: uriString)

        ndefSession = NFCNDEFReaderSession(delegate: self, queue: nil, invalidateAfterFirstRead: false)
        ndefSession?.alertMessage = "Hold your iPhone near the NFC tag to write."
        ndefSession?.begin()
        isScanning = true
    }

    /// Diagnose a tag: read UID, tag type, memory size, NDEF status, and all NDEF records.
    func scanForDiagnostics() {
        guard NFCTagReaderSession.readingAvailable else {
            errorMessage = "NFC is not available on this device."
            return
        }
        mode = .diagnose
        diagnosticResult = nil
        errorMessage = nil
        // Poll both ISO 14443 and ISO 15693 to detect the widest range of tags
        tagSession = NFCTagReaderSession(pollingOption: [.iso14443, .iso15693], delegate: self, queue: nil)
        tagSession?.alertMessage = "Hold your iPhone near the NFC tag to diagnose."
        tagSession?.begin()
        isScanning = true
    }
}

// MARK: - NDEF Reader Delegate

extension NFCService: NFCNDEFReaderSessionDelegate {

    func readerSession(_ session: NFCNDEFReaderSession, didInvalidateWithError error: Error) {
        DispatchQueue.main.async { [weak self] in
            self?.isScanning = false
            let nfcError = error as? NFCReaderError
            // Don't report user-cancelled as an error
            if nfcError?.code != .readerSessionInvalidationErrorUserCanceled,
               nfcError?.code != .readerSessionInvalidationErrorFirstNDEFTagRead {
                self?.errorMessage = error.localizedDescription
            }
        }
    }

    func readerSession(_ session: NFCNDEFReaderSession, didDetectNDEFs messages: [NFCNDEFMessage]) {
        // Used in read mode (invalidateAfterFirstRead: true)
        guard mode == .readNDEF else { return }
        handleNDEFMessages(messages)
    }

    func readerSession(_ session: NFCNDEFReaderSession, didDetect tags: [NFCNDEFTag]) {
        guard let tag = tags.first else {
            session.invalidate(errorMessage: "No tag found.")
            return
        }

        session.connect(to: tag) { [weak self] error in
            guard let self else { return }
            if let error {
                session.invalidate(errorMessage: "Connection failed: \(error.localizedDescription)")
                return
            }

            if self.mode == .readNDEF {
                tag.readNDEF { message, error in
                    if let error {
                        session.invalidate(errorMessage: "Read failed: \(error.localizedDescription)")
                        return
                    }
                    if let message {
                        self.handleNDEFMessages([message])
                    } else {
                        DispatchQueue.main.async {
                            self.errorMessage = "No valid poster tag data found."
                        }
                    }
                    session.invalidate()
                }
            } else if self.mode == .writeNDEF, let payload = self.writePayload {
                tag.queryNDEFStatus { status, capacity, error in
                    guard error == nil else {
                        session.invalidate(errorMessage: "Failed to query tag status.")
                        return
                    }

                    switch status {
                    case .notSupported:
                        session.invalidate(errorMessage: "This tag doesn't support NDEF.")
                    case .readOnly:
                        session.invalidate(errorMessage: "This tag is read-only.")
                    case .readWrite:
                        let message = NFCNDEFMessage(records: [payload])
                        tag.writeNDEF(message) { error in
                            DispatchQueue.main.async {
                                if let error {
                                    self.lastWriteSuccess = false
                                    self.errorMessage = error.localizedDescription
                                    session.invalidate(errorMessage: "Write failed: \(error.localizedDescription)")
                                } else {
                                    self.lastWriteSuccess = true
                                    session.alertMessage = "Tag written successfully!"
                                    session.invalidate()
                                }
                            }
                        }
                    @unknown default:
                        session.invalidate(errorMessage: "Unknown tag status.")
                    }
                }
            } else {
                session.invalidate(errorMessage: "No tag found.")
            }
        }
    }

    private func handleNDEFMessages(_ messages: [NFCNDEFMessage]) {
        for message in messages {
            for record in message.records where record.typeNameFormat == .nfcWellKnown {
                if let typeString = String(data: record.type, encoding: .utf8),
                   typeString == "U" {
                    // URI record
                    if let tagID = NFCPayloadParser.extractTagID(from: record.payload) {
                        DispatchQueue.main.async { [weak self] in
                            self?.lastScanResult = ScanResult(tagID: tagID)
                        }
                        return
                    }
                }
            }
        }
        DispatchQueue.main.async { [weak self] in
            self?.errorMessage = "No valid poster tag data found."
        }
    }
}

// MARK: - Tag Reader Delegate

extension NFCService: NFCTagReaderSessionDelegate {

    func tagReaderSession(_ session: NFCTagReaderSession, didInvalidateWithError error: Error) {
        DispatchQueue.main.async { [weak self] in
            self?.isScanning = false
            let nfcError = error as? NFCReaderError
            if nfcError?.code != .readerSessionInvalidationErrorUserCanceled {
                self?.errorMessage = error.localizedDescription
            }
        }
    }

    func tagReaderSessionDidBecomeActive(_ session: NFCTagReaderSession) {
        // Session is active, waiting for tags
    }

    func tagReaderSession(_ session: NFCTagReaderSession, didDetect tags: [NFCTag]) {
        guard let tag = tags.first else {
            session.invalidate(errorMessage: "No tags found.")
            return
        }

        session.connect(to: tag) { [weak self] error in
            if let error {
                session.invalidate(errorMessage: "Connection failed: \(error.localizedDescription)")
                return
            }

            guard let self else { return }

            if self.mode == .diagnose {
                self.handleDiagnosticTag(tag, session: session)
                return
            }

            switch tag {
            case .miFare(let miFareTag):
                let uid = miFareTag.identifier.map { String(format: "%02X", $0) }.joined()
                DispatchQueue.main.async {
                    self.lastDetectedUID = uid
                }
                session.alertMessage = "Tag ID: \(uid)"
                session.invalidate()

            case .iso7816(let iso7816Tag):
                let uid = iso7816Tag.identifier.map { String(format: "%02X", $0) }.joined()
                DispatchQueue.main.async {
                    self.lastDetectedUID = uid
                }
                session.alertMessage = "Tag ID: \(uid)"
                session.invalidate()

            default:
                session.invalidate(errorMessage: "Unsupported tag type.")
            }
        }
    }

    // MARK: - Diagnostic Handling

    private func handleDiagnosticTag(_ tag: NFCTag, session: NFCTagReaderSession) {
        var result = TagDiagnosticResult()

        switch tag {
        case .miFare(let miFareTag):
            result.uid = miFareTag.identifier.map { String(format: "%02X", $0) }.joined()
            result.uidLength = miFareTag.identifier.count
            result.technology = "ISO 14443 (NFC-A)"

            switch miFareTag.mifareFamily {
            case .ultralight:
                result.tagFamily = "MIFARE Ultralight (NTAG series likely)"
            case .plus:
                result.tagFamily = "MIFARE Plus"
            case .desfire:
                result.tagFamily = "MIFARE DESFire"
            @unknown default:
                result.tagFamily = "MIFARE (unknown family)"
            }

            // NFCMiFareTag conforms to NFCNDEFTag — read version info then NDEF
            self.readMemorySizeViaMiFare(miFareTag: miFareTag, result: result, session: session)

        case .iso7816(let iso7816Tag):
            result.uid = iso7816Tag.identifier.map { String(format: "%02X", $0) }.joined()
            result.uidLength = iso7816Tag.identifier.count
            result.technology = "ISO 7816"
            result.tagFamily = "ISO 7816 Smart Card"
            let aid = iso7816Tag.initialSelectedAID
            if !aid.isEmpty {
                result.extraInfo.append("AID: \(aid)")
            }
            self.finishDiagnostic(result: result, session: session)

        case .iso15693(let iso15693Tag):
            result.uid = iso15693Tag.identifier.map { String(format: "%02X", $0) }.joined()
            result.uidLength = iso15693Tag.identifier.count
            result.technology = "ISO 15693 (NFC-V)"
            result.tagFamily = "ISO 15693 / ICODE / RFID-like"
            result.extraInfo.append("IC Manufacturer Code: \(iso15693Tag.icManufacturerCode)")
            result.extraInfo.append("IC Serial Number: \(iso15693Tag.icSerialNumber.map { String(format: "%02X", $0) }.joined())")
            self.finishDiagnostic(result: result, session: session)

        case .feliCa(let feliCaTag):
            result.uid = feliCaTag.currentIDm.map { String(format: "%02X", $0) }.joined()
            result.uidLength = feliCaTag.currentIDm.count
            result.technology = "FeliCa (NFC-F)"
            result.tagFamily = "FeliCa"
            self.finishDiagnostic(result: result, session: session)

        @unknown default:
            result.tagFamily = "Unknown tag type"
            self.finishDiagnostic(result: result, session: session)
        }
    }

    private func readMemorySizeViaMiFare(miFareTag: NFCMiFareTag, result: TagDiagnosticResult, session: NFCTagReaderSession) {
        var result = result
        // NTAG/Ultralight: GET_VERSION command (0x60)
        let getVersionCommand = Data([0x60])
        miFareTag.sendMiFareCommand(commandPacket: getVersionCommand) { [weak self] data, error in
            if error == nil, data.count >= 7 {
                let storageCode = data[6]
                let memoryBytes = self?.ntag215MemorySize(storageCode: storageCode)
                result.memorySize = memoryBytes
                // Identify specific NTAG type from version response
                let productType = data[2]
                let productSubtype = data[3]
                let majorVersion = data[4]
                let minorVersion = data[5]
                result.extraInfo.append("IC version: \(data.map { String(format: "%02X", $0) }.joined(separator: " "))")
                if productType == 0x04 {
                    switch storageCode {
                    case 0x0F: result.tagFamily = "NTAG213 (180 bytes usable)"
                    case 0x11: result.tagFamily = "NTAG215 (504 bytes usable)"
                    case 0x13: result.tagFamily = "NTAG216 (888 bytes usable)"
                    default: result.tagFamily = "NTAG2xx (storage code: 0x\(String(format: "%02X", storageCode)))"
                    }
                } else {
                    result.extraInfo.append("Product type: 0x\(String(format: "%02X", productType)), subtype: 0x\(String(format: "%02X", productSubtype)), ver: \(majorVersion).\(minorVersion)")
                }
            } else {
                result.extraInfo.append("GET_VERSION failed — may not be NTAG. Error: \(error?.localizedDescription ?? "unknown")")
            }

            // Now try to query NDEF status via the NDEF interface
            // NFCMiFareTag conforms to NFCNDEFTag
            self?.queryNDEFAndFinish(ndefTag: miFareTag, result: result, session: session)
        }
    }

    private func queryNDEFAndFinish(ndefTag: NFCNDEFTag, result: TagDiagnosticResult, session: NFCTagReaderSession) {
        var result = result
        ndefTag.queryNDEFStatus { [weak self] status, capacity, error in
            switch status {
            case .notSupported:
                result.ndefStatus = "Not NDEF formatted"
                result.isWritable = false
            case .readOnly:
                result.ndefStatus = "NDEF read-only"
                result.ndefCapacity = capacity
                result.isWritable = false
            case .readWrite:
                result.ndefStatus = "NDEF read-write"
                result.ndefCapacity = capacity
                result.isWritable = true
            @unknown default:
                result.ndefStatus = "Unknown NDEF status"
            }

            if error != nil {
                result.ndefStatus = "NDEF query failed: \(error!.localizedDescription)"
            }

            // Now try to read NDEF messages
            ndefTag.readNDEF { message, error in
                if let message {
                    for record in message.records {
                        var ndefRecord = DiagnosticNDEFRecord()
                        ndefRecord.typeNameFormat = self?.tNFDescription(record.typeNameFormat) ?? "unknown"
                        ndefRecord.type = String(data: record.type, encoding: .utf8) ?? record.type.map { String(format: "%02X", $0) }.joined()
                        ndefRecord.payloadLength = record.payload.count

                        // Try to interpret the payload
                        if record.typeNameFormat == .nfcWellKnown,
                           let typeStr = String(data: record.type, encoding: .utf8), typeStr == "U" {
                            // URI record
                            if record.payload.count >= 1 {
                                let prefixCode = record.payload[0]
                                let uriSuffix = String(data: record.payload[1...], encoding: .utf8) ?? ""
                                let prefix = self?.uriPrefix(for: prefixCode) ?? ""
                                ndefRecord.content = prefix + uriSuffix
                                ndefRecord.recordType = "URI"
                            }
                        } else if record.typeNameFormat == .nfcWellKnown,
                                  let typeStr = String(data: record.type, encoding: .utf8), typeStr == "T" {
                            // Text record
                            if record.payload.count >= 1 {
                                let langCodeLen = Int(record.payload[0] & 0x3F)
                                if record.payload.count > 1 + langCodeLen {
                                    let textData = record.payload[(1 + langCodeLen)...]
                                    ndefRecord.content = String(data: textData, encoding: .utf8) ?? "(unreadable)"
                                    ndefRecord.recordType = "Text"
                                }
                            }
                        } else {
                            ndefRecord.content = record.payload.map { String(format: "%02X", $0) }.joined(separator: " ")
                            ndefRecord.recordType = "Raw"
                        }

                        result.ndefRecords.append(ndefRecord)
                    }
                } else if let error {
                    result.extraInfo.append("NDEF read: \(error.localizedDescription)")
                } else {
                    result.extraInfo.append("No NDEF messages on tag")
                }

                self?.finishDiagnostic(result: result, session: session)
            }
        }
    }

    private func finishDiagnostic(result: TagDiagnosticResult, session: NFCTagReaderSession) {
        DispatchQueue.main.async { [weak self] in
            self?.diagnosticResult = result
        }
        session.alertMessage = "Tag scanned: \(result.tagFamily ?? "Unknown")"
        session.invalidate()
    }

    private func ntag215MemorySize(storageCode: UInt8) -> Int? {
        // NTAG storage code → total user memory in bytes
        switch storageCode {
        case 0x0F: return 180   // NTAG213
        case 0x11: return 504   // NTAG215
        case 0x13: return 888   // NTAG216
        default: return nil
        }
    }

    private func tNFDescription(_ tnf: NFCTypeNameFormat) -> String {
        switch tnf {
        case .empty: return "Empty"
        case .nfcWellKnown: return "NFC Well Known (RTD)"
        case .media: return "Media (RFC 2046)"
        case .absoluteURI: return "Absolute URI"
        case .nfcExternal: return "NFC External"
        case .unchanged: return "Unchanged"
        case .unknown: return "Unknown"
        @unknown default: return "Unrecognized"
        }
    }

    private func uriPrefix(for code: UInt8) -> String {
        let prefixes: [UInt8: String] = [
            0x00: "", 0x01: "http://www.", 0x02: "https://www.",
            0x03: "http://", 0x04: "https://", 0x05: "tel:",
            0x06: "mailto:", 0x07: "ftp://anonymous:anonymous@",
        ]
        return prefixes[code] ?? ""
    }
}

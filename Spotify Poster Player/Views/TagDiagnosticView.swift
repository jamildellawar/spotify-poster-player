import SwiftUI

struct TagDiagnosticView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    if let result = appState.nfcService.diagnosticResult {
                        resultView(result)
                    } else {
                        scanPrompt
                    }
                }
                .padding(24)
            }
            .navigationTitle("Tag Diagnostics")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    // MARK: - Scan Prompt

    private var scanPrompt: some View {
        VStack(spacing: 16) {
            Image(systemName: "sensor.tag.radiowaves.forward.fill")
                .font(.system(size: 60))
                .foregroundStyle(.blue)

            Text("Diagnose NFC Tag")
                .font(.title2.bold())

            Text("Scan any NFC or RFID tag to see its type, UID, memory, NDEF data, and whether it's compatible with this app.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button {
                appState.nfcService.scanForDiagnostics()
            } label: {
                Label("Scan Tag", systemImage: "wave.3.right")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(.blue)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 25))
            }

            if let error = appState.nfcService.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
            }
        }
    }

    // MARK: - Result View

    private func resultView(_ result: TagDiagnosticResult) -> some View {
        VStack(spacing: 16) {
            // Summary banner
            summaryBanner(result)

            // Tag Info section
            infoSection("Tag Identity") {
                infoRow("UID", result.uid)
                infoRow("UID Length", "\(result.uidLength) bytes (\(result.uidLength * 8)-bit)")
                infoRow("Technology", result.technology)
                if let family = result.tagFamily {
                    infoRow("Tag Type", family)
                }
            }

            // Memory section
            infoSection("Memory & NDEF") {
                if let memSize = result.memorySize {
                    infoRow("User Memory", "\(memSize) bytes")
                }
                if let ndefStatus = result.ndefStatus {
                    infoRow("NDEF Status", ndefStatus)
                }
                if result.ndefCapacity > 0 {
                    infoRow("NDEF Capacity", "\(result.ndefCapacity) bytes")
                }
                if let writable = result.isWritable {
                    infoRow("Writable", writable ? "Yes" : "No")
                }
            }

            // NDEF Records
            if !result.ndefRecords.isEmpty {
                infoSection("NDEF Records (\(result.ndefRecords.count))") {
                    ForEach(Array(result.ndefRecords.enumerated()), id: \.offset) { index, record in
                        VStack(alignment: .leading, spacing: 4) {
                            if index > 0 {
                                Divider()
                                    .padding(.vertical, 4)
                            }
                            Text("Record \(index + 1): \(record.recordType)")
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)
                            infoRow("TNF", record.typeNameFormat)
                            infoRow("Type", record.type)
                            infoRow("Size", "\(record.payloadLength) bytes")
                            if !record.content.isEmpty {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Content")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Text(record.content)
                                        .font(.system(.caption, design: .monospaced))
                                        .textSelection(.enabled)
                                        .padding(8)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(.quaternary)
                                        .clipShape(RoundedRectangle(cornerRadius: 6))
                                }
                            }
                        }
                    }
                }
            }

            // Extra info
            if !result.extraInfo.isEmpty {
                infoSection("Raw Details") {
                    ForEach(result.extraInfo, id: \.self) { info in
                        Text(info)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            // Scan again button
            Button {
                appState.nfcService.scanForDiagnostics()
            } label: {
                Label("Scan Another Tag", systemImage: "wave.3.right")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(.blue)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 25))
            }
        }
    }

    // MARK: - Components

    private func summaryBanner(_ result: TagDiagnosticResult) -> some View {
        HStack(spacing: 12) {
            Image(systemName: result.isNTAG215 ? "checkmark.circle.fill" :
                    result.isNFCCompatible && result.isWritable == true ? "checkmark.circle.fill" :
                    "exclamationmark.triangle.fill")
                .font(.title2)
                .foregroundStyle(result.isNTAG215 ? .green :
                                    result.isNFCCompatible && result.isWritable == true ? .green :
                                    result.isNFCCompatible ? .orange : .red)

            Text(result.summary)
                .font(.subheadline.weight(.medium))
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background((result.isNTAG215 || (result.isNFCCompatible && result.isWritable == true)) ?
                     Color.green.opacity(0.1) :
                        result.isNFCCompatible ? Color.orange.opacity(0.1) : Color.red.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func infoSection(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
            VStack(alignment: .leading, spacing: 6) {
                content()
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.secondary.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 100, alignment: .leading)
            Text(value)
                .font(.system(.caption, design: .monospaced))
                .textSelection(.enabled)
        }
    }
}

#Preview {
    TagDiagnosticView()
        .environment(AppState())
}

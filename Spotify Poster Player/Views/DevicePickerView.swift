import SwiftUI

struct DevicePickerView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if appState.playbackService.devices.isEmpty {
                    ContentUnavailableView {
                        Label("No Devices Found", systemImage: "hifispeaker.slash")
                    } description: {
                        Text("Open Spotify on a device and try again.")
                    } actions: {
                        Button("Refresh") {
                            Task {
                                try? await appState.playbackService.fetchDevices()
                            }
                        }
                    }
                } else {
                    List(appState.playbackService.devices) { device in
                        Button {
                            Task {
                                await appState.playOnDevice(device.id)
                                dismiss()
                            }
                        } label: {
                            HStack {
                                Image(systemName: iconName(for: device.type))
                                    .foregroundStyle(.green)
                                    .frame(width: 30)

                                VStack(alignment: .leading) {
                                    Text(device.name)
                                        .font(.body)
                                    Text(device.type)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                if device.isActive {
                                    Text("Active")
                                        .font(.caption)
                                        .foregroundStyle(.green)
                                }
                            }
                        }
                        .tint(.primary)
                    }
                }
            }
            .navigationTitle("Select Device")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        Task { try? await appState.playbackService.fetchDevices() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
        }
    }

    private func iconName(for type: String) -> String {
        switch type.lowercased() {
        case "computer": return "laptopcomputer"
        case "smartphone": return "iphone"
        case "speaker": return "hifispeaker.fill"
        case "tv": return "tv"
        default: return "hifispeaker"
        }
    }
}

#Preview {
    DevicePickerView()
        .environment(AppState())
}

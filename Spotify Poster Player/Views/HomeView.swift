import SwiftUI
import UIKit

struct HomeView: View {
    @Environment(AppState.self) private var appState
    @State private var showSetup = false
    @State private var showDiagnostic = false
    @State private var showTagManagement = false
    @Environment(\.scenePhase) private var scenePhase
    private let impactHaptic = UIImpactFeedbackGenerator(style: .medium)

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Spacer()

                // Now Playing
                if let nowPlaying = appState.nowPlaying {
                    VStack(spacing: 12) {
                        AsyncImage(url: nowPlaying.albumImageURL) { phase in
                            switch phase {
                            case .success(let image):
                                image
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                                    .transition(.scale.combined(with: .opacity))
                            case .failure:
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(.quaternary)
                                    .overlay {
                                        Image(systemName: "exclamationmark.triangle")
                                            .font(.largeTitle)
                                            .foregroundStyle(.secondary)
                                    }
                            case .empty:
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(.quaternary)
                                    .overlay {
                                        ProgressView()
                                    }
                            @unknown default:
                                EmptyView()
                            }
                        }
                        .frame(maxWidth: 200, maxHeight: 200)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .shadow(radius: 8)

                        Text(nowPlaying.songName)
                            .font(.headline)
                        Text(nowPlaying.artistName)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(nowPlaying.albumName)
                            .font(.caption)
                            .foregroundStyle(.tertiary)

                        HStack(spacing: 32) {
                            Button {
                                Task { try? await appState.playbackService.skipToPrevious() }
                            } label: {
                                Image(systemName: "backward.fill")
                                    .font(.title2)
                            }

                            Button {
                                let wasPlaying = appState.nowPlaying?.isPlaying == true
                                appState.nowPlaying?.isPlaying = !wasPlaying
                                Task {
                                    if wasPlaying {
                                        try? await appState.playbackService.pause()
                                    } else {
                                        try? await appState.playbackService.resume()
                                    }
                                }
                            } label: {
                                Image(systemName: nowPlaying.isPlaying ? "pause.fill" : "play.fill")
                                    .font(.largeTitle)
                            }

                            Button {
                                Task { try? await appState.playbackService.skipToNext() }
                            } label: {
                                Image(systemName: "forward.fill")
                                    .font(.title2)
                            }
                        }
                        .foregroundStyle(.green)
                        .padding(.top, 4)
                    }
                    .transition(.scale.combined(with: .opacity))
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "wave.3.right")
                            .font(.system(size: 60))
                            .foregroundStyle(.secondary)
                        Text("Hold your phone near a poster to play")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                // Scan button
                Button {
                    impactHaptic.impactOccurred()
                    appState.nfcService.scanForPlayback()
                } label: {
                    Label("Scan Poster", systemImage: "wave.3.right")
                        .font(.title3.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(.green)
                        .foregroundStyle(.black)
                        .clipShape(RoundedRectangle(cornerRadius: 25))
                }

                // Setup button
                Button {
                    showSetup = true
                } label: {
                    Label("Set Up New Tag", systemImage: "tag.fill")
                        .font(.body.weight(.medium))
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(.secondary.opacity(0.15))
                        .foregroundStyle(.primary)
                        .clipShape(RoundedRectangle(cornerRadius: 25))
                }
            }
            .padding(24)
            .navigationTitle("Poster Player")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("My Tags", systemImage: "tag.fill") {
                            showTagManagement = true
                        }
                        Button("Switch Device", systemImage: "hifispeaker") {
                            Task {
                                try? await appState.playbackService.fetchDevices()
                                appState.showDevicePicker = true
                            }
                        }
                        Button("Diagnose Tag", systemImage: "sensor.tag.radiowaves.forward") {
                            showDiagnostic = true
                        }
                        Button("Log Out", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                            appState.authService.logout()
                        }
                    } label: {
                        Image(systemName: "gearshape")
                    }
                }
            }
            .sheet(isPresented: $showSetup) {
                SetupTagView()
            }
            .sheet(isPresented: $showDiagnostic) {
                TagDiagnosticView()
            }
            .sheet(isPresented: $showTagManagement) {
                TagManagementView()
            }
            .sheet(isPresented: Bindable(appState).showNowPlaying) {
                NowPlayingView()
                    .presentationDetents([.medium, .large])
            }
            .sheet(isPresented: Bindable(appState).showDevicePicker) {
                DevicePickerView()
                    .presentationDetents([.medium])
            }
            .overlay {
                if appState.isLoading {
                    ProgressView("Loading...")
                        .padding()
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
                }
            }
            .alert("Error", isPresented: .init(
                get: { appState.errorMessage != nil },
                set: { if !$0 { appState.errorMessage = nil } }
            )) {
                Button("OK") { appState.errorMessage = nil }
            } message: {
                if let msg = appState.errorMessage {
                    Text(msg)
                }
            }
            .onAppear {
                appState.startPolling()
            }
            .onDisappear {
                appState.stopPolling()
            }
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .active:
                    appState.startPolling()
                case .inactive, .background:
                    appState.stopPolling()
                @unknown default:
                    break
                }
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: appState.nowPlaying != nil)
            .onChange(of: appState.nfcService.lastScanResult) { _, result in
                if let result {
                    Task { await appState.handlePlayRequest(tagID: result.tagID) }
                }
            }
        }
    }
}

#Preview {
    HomeView()
        .environment(AppState())
}

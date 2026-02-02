import SwiftUI

struct NowPlayingView: View {
    @Environment(AppState.self) private var appState
    @State private var appeared = false

    private var playbackService: SpotifyPlaybackService {
        appState.playbackService
    }

    var body: some View {
        VStack(spacing: 20) {
            // Drag indicator
            RoundedRectangle(cornerRadius: 3)
                .fill(.secondary.opacity(0.5))
                .frame(width: 40, height: 5)
                .padding(.top, 8)

            if let album = appState.currentAlbum {
                AsyncImage(url: album.largestImageURL) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                } placeholder: {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(.quaternary)
                        .overlay {
                            Image(systemName: "music.note")
                                .font(.largeTitle)
                                .foregroundStyle(.secondary)
                        }
                }
                .frame(maxWidth: 200, maxHeight: 200)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .shadow(radius: 10)
                .scaleEffect(appeared ? 1.0 : 0.8)
                .opacity(appeared ? 1.0 : 0.0)

                VStack(spacing: 4) {
                    Text(album.name)
                        .font(.title3.bold())
                        .multilineTextAlignment(.center)
                    Text(album.artistName)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .opacity(appeared ? 1.0 : 0.0)
                .offset(y: appeared ? 0 : 10)

                HStack(spacing: 32) {
                    Button {
                        Task { try? await playbackService.skipToPrevious() }
                    } label: {
                        Image(systemName: "backward.fill")
                            .font(.title2)
                    }

                    Button {
                        Task {
                            if appState.nowPlaying?.isPlaying == true {
                                try? await playbackService.pause()
                            } else {
                                try? await playbackService.resume()
                            }
                        }
                    } label: {
                        Image(systemName: appState.nowPlaying?.isPlaying == true ? "pause.fill" : "play.fill")
                            .font(.largeTitle)
                    }

                    Button {
                        Task { try? await playbackService.skipToNext() }
                    } label: {
                        Image(systemName: "forward.fill")
                            .font(.title2)
                    }
                }
                .foregroundStyle(.green)
                .opacity(appeared ? 1.0 : 0.0)

                HStack(spacing: 6) {
                    Image(systemName: "speaker.wave.2.fill")
                        .foregroundStyle(.green)
                        .font(.caption)
                        .symbolEffect(.pulse, options: .repeating)
                    Text("Now Playing on Spotify")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .opacity(appeared ? 1.0 : 0.0)
            } else {
                ProgressView()
            }

        }
        .padding()
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) {
                appeared = true
            }
        }
    }
}

#Preview {
    NowPlayingView()
        .environment(AppState())
}

import SwiftUI
import AuthenticationServices

struct AuthView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @State private var isAuthenticating = false
    @State private var authError: String?

    var body: some View {
        VStack(spacing: 32) {
            Spacer()

            Image(systemName: "music.note.house.fill")
                .font(.system(size: 80))
                .foregroundStyle(.green)

            VStack(spacing: 8) {
                Text("Spotify Poster Player")
                    .font(.largeTitle.bold())
                Text("Tap your album posters to play music")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                startAuth()
            } label: {
                HStack {
                    if isAuthenticating {
                        ProgressView()
                            .tint(.black)
                    }
                    Text("Connect Spotify")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(.green)
                .foregroundStyle(.black)
                .clipShape(RoundedRectangle(cornerRadius: 25))
            }
            .disabled(isAuthenticating)

            if let authError {
                Text(authError)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(32)
    }

    private func startAuth() {
        isAuthenticating = true
        authError = nil

        let authURL = appState.authService.buildAuthURL()

        Task {
            do {
                let callbackURL = try await webAuthenticationSession.authenticate(
                    using: authURL,
                    callbackURLScheme: SpotifyConstants.urlScheme
                )
                try await appState.authService.handleCallback(url: callbackURL)
                await appState.resumePendingPlayIfNeeded()
            } catch {
                if (error as? ASWebAuthenticationSessionError)?.code != .canceledLogin {
                    authError = error.localizedDescription
                }
            }
            isAuthenticating = false
        }
    }
}

#Preview {
    AuthView()
        .environment(AppState())
}

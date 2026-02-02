import SwiftUI

struct ContentView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        Group {
            if appState.authService.isAuthenticated {
                HomeView()
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            } else {
                AuthView()
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.35), value: appState.authService.isAuthenticated)
    }
}

#Preview {
    ContentView()
        .environment(AppState())
}

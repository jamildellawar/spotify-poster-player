import SwiftUI
import UIKit

struct SetupTagView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    @State private var step: SetupStep = .scanTag
    @State private var tagUID: String = ""
    @State private var albumLink: String = ""
    @State private var albumName: String = ""
    @State private var artistName: String = ""
    @State private var isWriting = false
    @State private var isSaving = false
    @State private var isFetchingAlbum = false
    @State private var setupError: String?

    // Search state
    @State private var searchMode: SearchContentType = .album
    @State private var searchQuery: String = ""
    @State private var searchResults: [AlbumInfo] = []
    @State private var playlistSearchResults: [PlaylistInfo] = []
    @State private var isSearching = false
    @State private var selectedAlbum: AlbumInfo?
    @State private var selectedPlaylist: PlaylistInfo?
    @State private var searchTask: Task<Void, Never>?
    @State private var showLinkInput = false

    private let haptic = UINotificationFeedbackGenerator()
    private let impactHaptic = UIImpactFeedbackGenerator(style: .medium)

    enum SetupStep {
        case scanTag
        case enterAlbum
        case writeTag
        case done
    }

    enum SearchContentType: String, CaseIterable {
        case album = "Album"
        case playlist = "Playlist"
    }

    var body: some View {
        NavigationStack {
            mainContent
                .padding(24)
                .navigationTitle("Set Up Tag")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                }
                .onChange(of: appState.nfcService.lastDetectedUID) { _, uid in
                    if let uid {
                        tagUID = uid
                        haptic.notificationOccurred(.success)
                        withAnimation(.easeInOut(duration: 0.3)) {
                            step = .enterAlbum
                        }
                    }
                }
                .onChange(of: albumLink) {
                    if showLinkInput {
                        fetchAlbumMetadata()
                    }
                }
                .onChange(of: searchQuery) {
                    performSearch()
                }
                .onChange(of: appState.nfcService.lastWriteSuccess) { _, success in
                    if success == true {
                        isWriting = false
                        haptic.notificationOccurred(.success)
                        withAnimation(.easeInOut(duration: 0.3)) {
                            step = .done
                        }
                    } else if success == false {
                        isWriting = false
                        haptic.notificationOccurred(.error)
                        setupError = appState.nfcService.errorMessage ?? "Write failed."
                    }
                }
        }
    }

    private var mainContent: some View {
        VStack(spacing: 24) {
            progressIndicator
            if step == .enterAlbum {
                ScrollView {
                    currentStepView
                }
                .scrollDismissesKeyboard(.interactively)
            } else {
                currentStepView
                Spacer()
            }
        }
    }

    private var progressIndicator: some View {
        HStack(spacing: 8) {
            stepCircle(1, active: step == .scanTag, done: step != .scanTag)
            stepLine(filled: step != .scanTag)
            stepCircle(2, active: step == .enterAlbum, done: step == .writeTag || step == .done)
            stepLine(filled: step == .writeTag || step == .done)
            stepCircle(3, active: step == .writeTag, done: step == .done)
        }
        .padding(.horizontal)
    }

    @ViewBuilder
    private var currentStepView: some View {
        Group {
            switch step {
            case .scanTag:
                scanTagStep
            case .enterAlbum:
                enterAlbumStep
            case .writeTag:
                writeTagStep
            case .done:
                doneStep
            }
        }
        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                removal: .move(edge: .leading).combined(with: .opacity)))
    }

    // MARK: - Step Views

    private var scanTagStep: some View {
        VStack(spacing: 16) {
            Image(systemName: "sensor.tag.radiowaves.forward.fill")
                .font(.system(size: 60))
                .foregroundStyle(.green)

            Text("Scan Your NFC Tag")
                .font(.title2.bold())
            Text("Hold your iPhone near the NFC tag to read its unique ID.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button {
                appState.nfcService.scanForUID()
            } label: {
                Label("Scan Tag", systemImage: "wave.3.right")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(.green)
                    .foregroundStyle(.black)
                    .clipShape(RoundedRectangle(cornerRadius: 25))
            }
        }
    }

    private var enterAlbumStep: some View {
        VStack(spacing: 16) {
            albumStepHeader

            if selectedAlbum != nil || selectedPlaylist != nil {
                confirmationCard
            } else if showLinkInput {
                linkInputFields
            } else {
                searchField
            }

            errorText
            nextButton
        }
    }

    private var albumStepHeader: some View {
        VStack(spacing: 8) {
            let hasNoResults = searchMode == .album ? searchResults.isEmpty : playlistSearchResults.isEmpty
            if selectedAlbum != nil || selectedPlaylist != nil || showLinkInput || hasNoResults {
                Image(systemName: searchMode == .album ? "music.note.list" : "music.note.list")
                    .font(.system(size: 60))
                    .foregroundStyle(.green)
                Text(searchMode == .album ? "Choose an Album" : "Choose a Playlist")
                    .font(.title2.bold())
            }
            Text("Tag ID: \(tagUID)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Search Mode

    private var searchField: some View {
        VStack(spacing: 12) {
            Picker("", selection: $searchMode) {
                ForEach(SearchContentType.allCases, id: \.self) { type in
                    Text(type.rawValue).tag(type)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: searchMode) {
                clearSelection()
            }

            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField(searchMode == .album ? "Search albums or artists..." : "Search playlists...", text: $searchQuery)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                if isSearching {
                    ProgressView()
                        .controlSize(.mini)
                }
                if !searchQuery.isEmpty {
                    Button {
                        searchQuery = ""
                        searchResults = []
                        playlistSearchResults = []
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(10)
            .background(.quaternary)
            .clipShape(RoundedRectangle(cornerRadius: 10))

            if searchMode == .album && !searchResults.isEmpty {
                albumSearchResultsList
            } else if searchMode == .playlist && !playlistSearchResults.isEmpty {
                playlistSearchResultsList
            }

            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showLinkInput = true
                }
            } label: {
                Text("Paste a Spotify link instead")
                    .font(.footnote)
                    .foregroundStyle(.green)
            }
        }
    }

    private var albumSearchResultsList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(searchResults) { album in
                    Button {
                        selectAlbum(album)
                    } label: {
                        searchResultRow(name: album.name, subtitle: album.artistName, imageURL: album.smallestImageURL)
                    }
                    .buttonStyle(.plain)

                    if album.id != searchResults.last?.id {
                        Divider()
                            .padding(.leading, 56)
                    }
                }
            }
        }
        .frame(maxHeight: 280)
        .background(.quaternary.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private var playlistSearchResultsList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(playlistSearchResults) { playlist in
                    Button {
                        selectPlaylist(playlist)
                    } label: {
                        searchResultRow(name: playlist.name, subtitle: playlist.ownerName, imageURL: playlist.smallestImageURL)
                    }
                    .buttonStyle(.plain)

                    if playlist.id != playlistSearchResults.last?.id {
                        Divider()
                            .padding(.leading, 56)
                    }
                }
            }
        }
        .frame(maxHeight: 280)
        .background(.quaternary.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func searchResultRow(name: String, subtitle: String, imageURL: URL?) -> some View {
        HStack(spacing: 12) {
            AsyncImage(url: imageURL) { image in
                image
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } placeholder: {
                RoundedRectangle(cornerRadius: 4)
                    .fill(.quaternary)
                    .overlay {
                        Image(systemName: "music.note")
                            .foregroundStyle(.secondary)
                            .font(.caption2)
                    }
            }
            .frame(width: 44, height: 44)
            .clipShape(RoundedRectangle(cornerRadius: 4))

            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }

    // MARK: - Confirmation Card

    private var confirmationCard: some View {
        VStack(spacing: 12) {
            if let album = selectedAlbum {
                confirmationCardContent(name: album.name, subtitle: album.artistName, imageURL: album.largestImageURL)
            } else if let playlist = selectedPlaylist {
                confirmationCardContent(name: playlist.name, subtitle: playlist.ownerName, imageURL: playlist.largestImageURL)
            }

            Button {
                clearSelection()
            } label: {
                Text(selectedAlbum != nil ? "Change Album" : "Change Playlist")
                    .font(.footnote)
                    .foregroundStyle(.green)
            }
        }
    }

    private func confirmationCardContent(name: String, subtitle: String, imageURL: URL?) -> some View {
        HStack(spacing: 16) {
            AsyncImage(url: imageURL) { image in
                image
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } placeholder: {
                RoundedRectangle(cornerRadius: 8)
                    .fill(.quaternary)
                    .overlay {
                        Image(systemName: "music.note")
                            .foregroundStyle(.secondary)
                    }
            }
            .frame(width: 80, height: 80)
            .clipShape(RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 4) {
                Text(name)
                    .font(.headline)
                    .lineLimit(2)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()
        }
        .padding()
        .background(.quaternary.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Link Input Mode (Fallback)

    private var linkInputFields: some View {
        VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Spotify Link or URI")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                TextField("https://open.spotify.com/album/... or /playlist/...", text: $albumLink)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Name")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    if isFetchingAlbum {
                        ProgressView()
                            .controlSize(.mini)
                    }
                }
                TextField("Auto-filled from link", text: $albumName)
                    .textFieldStyle(.roundedBorder)
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Artist / Owner")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    if isFetchingAlbum {
                        ProgressView()
                            .controlSize(.mini)
                    }
                }
                TextField("Auto-filled from link", text: $artistName)
                    .textFieldStyle(.roundedBorder)
            }

            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showLinkInput = false
                }
            } label: {
                Text("Search instead")
                    .font(.footnote)
                    .foregroundStyle(.green)
            }
        }
    }

    @ViewBuilder
    private var errorText: some View {
        if let setupError {
            Text(setupError)
                .font(.caption)
                .foregroundStyle(.red)
        }
    }

    private var nextButton: some View {
        Button {
            validateAndProceed()
        } label: {
            Text("Next")
                .font(.body.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding()
                .background(canProceed ? .green : .secondary)
                .foregroundStyle(.black)
                .clipShape(RoundedRectangle(cornerRadius: 25))
        }
        .disabled(!canProceed)
    }

    private var writeTagStep: some View {
        VStack(spacing: 16) {
            Image(systemName: "square.and.pencil")
                .font(.system(size: 60))
                .foregroundStyle(.green)

            Text("Write Tag")
                .font(.title2.bold())
            Text("Hold your iPhone near the NFC tag to write the album link.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            errorText

            Button {
                writeAndSave()
            } label: {
                writeButtonLabel
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(.green)
                    .foregroundStyle(.black)
                    .clipShape(RoundedRectangle(cornerRadius: 25))
            }
            .disabled(isWriting || isSaving)
        }
    }

    private var writeButtonLabel: some View {
        HStack {
            if isWriting || isSaving {
                ProgressView()
                    .tint(.black)
            }
            Text(writeButtonText)
                .font(.body.weight(.semibold))
        }
    }

    private var writeButtonText: String {
        if isWriting { return "Writing..." }
        if isSaving { return "Saving..." }
        return "Write to Tag"
    }

    private var doneStep: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 60))
                .foregroundStyle(.green)

            Text("All Set!")
                .font(.title2.bold())
            Text("Your tag is ready. Scan it anytime to play \"\(albumName)\".")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button {
                dismiss()
            } label: {
                Text("Done")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(.green)
                    .foregroundStyle(.black)
                    .clipShape(RoundedRectangle(cornerRadius: 25))
            }
        }
    }

    // MARK: - Search

    private func performSearch() {
        searchTask?.cancel()
        guard !searchQuery.trimmingCharacters(in: .whitespaces).isEmpty else {
            searchResults = []
            playlistSearchResults = []
            return
        }
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }

            isSearching = true
            defer { isSearching = false }

            do {
                switch searchMode {
                case .album:
                    let results = try await appState.playbackService.searchAlbums(query: searchQuery)
                    guard !Task.isCancelled else { return }
                    searchResults = results
                case .playlist:
                    let results = try await appState.playbackService.searchPlaylists(query: searchQuery)
                    guard !Task.isCancelled else { return }
                    playlistSearchResults = results
                }
            } catch {
                guard !Task.isCancelled else { return }
                searchResults = []
                playlistSearchResults = []
            }
        }
    }

    private func selectAlbum(_ album: AlbumInfo) {
        impactHaptic.impactOccurred()
        withAnimation(.easeInOut(duration: 0.2)) {
            selectedAlbum = album
            selectedPlaylist = nil
        }
        albumLink = album.uri
        albumName = album.name
        artistName = album.artistName
    }

    private func selectPlaylist(_ playlist: PlaylistInfo) {
        impactHaptic.impactOccurred()
        withAnimation(.easeInOut(duration: 0.2)) {
            selectedPlaylist = playlist
            selectedAlbum = nil
        }
        albumLink = playlist.uri
        albumName = playlist.name
        artistName = playlist.ownerName
    }

    private func clearSelection() {
        withAnimation(.easeInOut(duration: 0.2)) {
            selectedAlbum = nil
            selectedPlaylist = nil
        }
        albumLink = ""
        albumName = ""
        artistName = ""
        searchQuery = ""
        searchResults = []
        playlistSearchResults = []
    }

    // MARK: - Album Fetch (Link Mode)

    @State private var fetchTask: Task<Void, Never>?

    private func fetchAlbumMetadata() {
        fetchTask?.cancel()
        fetchTask = Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }

            guard let uri = SpotifyPlaybackService.spotifyURI(from: albumLink) else { return }

            isFetchingAlbum = true
            defer { isFetchingAlbum = false }

            if let albumID = SpotifyPlaybackService.albumID(from: uri) {
                do {
                    let info = try await appState.playbackService.fetchAlbumInfo(albumID: albumID)
                    guard !Task.isCancelled else { return }
                    albumName = info.name
                    artistName = info.artistName
                } catch {
                    // Silently fail – user can still type manually
                }
            } else if let playlistID = SpotifyPlaybackService.playlistID(from: uri) {
                do {
                    let info = try await appState.playbackService.fetchPlaylistInfo(playlistID: playlistID)
                    guard !Task.isCancelled else { return }
                    albumName = info.name
                    artistName = info.ownerName
                } catch {
                    // Silently fail – user can still type manually
                }
            }
        }
    }

    // MARK: - Helpers

    private var canProceed: Bool {
        !albumLink.isEmpty && !albumName.isEmpty && !artistName.isEmpty &&
        SpotifyPlaybackService.spotifyURI(from: albumLink) != nil
    }

    private func validateAndProceed() {
        setupError = nil
        guard SpotifyPlaybackService.spotifyURI(from: albumLink) != nil else {
            haptic.notificationOccurred(.error)
            setupError = "Invalid Spotify link. Use a URL like https://open.spotify.com/album/... or https://open.spotify.com/playlist/..."
            return
        }
        impactHaptic.impactOccurred()
        withAnimation(.easeInOut(duration: 0.3)) {
            step = .writeTag
        }
    }

    private func writeAndSave() {
        setupError = nil
        isWriting = true
        appState.nfcService.writeTag(uid: tagUID)

        Task {
            while appState.nfcService.lastWriteSuccess == nil {
                try? await Task.sleep(for: .milliseconds(200))
            }
            guard appState.nfcService.lastWriteSuccess == true else { return }

            isSaving = true
            do {
                try await appState.handleTagSetup(
                    uid: tagUID,
                    albumLink: albumLink,
                    albumName: albumName,
                    artistName: artistName
                )
            } catch {
                setupError = error.localizedDescription
            }
            isSaving = false
        }
    }

    private func stepCircle(_ number: Int, active: Bool, done: Bool) -> some View {
        ZStack {
            Circle()
                .fill(done ? .green : active ? .green.opacity(0.3) : .secondary.opacity(0.2))
                .frame(width: 32, height: 32)
            if done {
                Image(systemName: "checkmark")
                    .font(.caption.bold())
                    .foregroundStyle(.black)
            } else {
                Text("\(number)")
                    .font(.caption.bold())
                    .foregroundStyle(active ? .green : .secondary)
            }
        }
    }

    private func stepLine(filled: Bool) -> some View {
        Rectangle()
            .frame(height: 2)
            .foregroundStyle(filled ? .green : .secondary)
    }
}

#Preview {
    SetupTagView()
        .environment(AppState())
}

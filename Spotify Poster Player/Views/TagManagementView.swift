import SwiftUI

struct TagManagementView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    @State private var tags: [TagMapping] = []
    @State private var isLoading = true
    @State private var loadError: String?
    @State private var deleteError: String?
    @State private var showDeleteError = false

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView()
                } else if let loadError {
                    ContentUnavailableView {
                        Label("Unable to Load", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(loadError)
                    } actions: {
                        Button("Retry") {
                            Task { await fetchTags() }
                        }
                    }
                } else if tags.isEmpty {
                    ContentUnavailableView {
                        Label("No Tags", systemImage: "tag.slash")
                    } description: {
                        Text("Tags you set up will appear here.")
                    }
                } else {
                    List {
                        ForEach(tags, id: \.tagId) { tag in
                            tagRow(tag)
                        }
                        .onDelete(perform: deleteTags)
                    }
                }
            }
            .navigationTitle("My Tags")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .alert("Delete Failed", isPresented: $showDeleteError) {
                Button("OK") { deleteError = nil }
            } message: {
                if let deleteError {
                    Text(deleteError)
                }
            }
            .task {
                await fetchTags()
            }
        }
    }

    private func fetchTags() async {
        isLoading = true
        loadError = nil
        do {
            let allTags = try await appState.tagAPIService.listTags()
            tags = allTags
            // Sync into cache for offline playback lookups
            for tag in allTags {
                appState.tagCacheService.cacheTag(tag)
            }
        } catch {
            loadError = error.localizedDescription
        }
        isLoading = false
    }

    private func tagRow(_ tag: TagMapping) -> some View {
        HStack(spacing: 12) {
            Image(systemName: SpotifyPlaybackService.isPlaylist(tag.albumUri) ? "music.note.list" : "opticaldisc")
                .font(.title3)
                .foregroundStyle(.green)
                .frame(width: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text(tag.albumName)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                Text(tag.artistName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(String(tag.tagId.prefix(12)) + "...")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
        }
    }

    private func deleteTags(at offsets: IndexSet) {
        let tagsToDelete = offsets.map { tags[$0] }
        for tag in tagsToDelete {
            Task {
                do {
                    try await appState.deleteTag(tagId: tag.tagId)
                    tags.removeAll { $0.tagId == tag.tagId }
                } catch {
                    deleteError = error.localizedDescription
                    showDeleteError = true
                }
            }
        }
    }
}

#Preview {
    TagManagementView()
        .environment(AppState())
}

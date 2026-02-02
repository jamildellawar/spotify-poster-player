import Foundation

@Observable
final class TagCacheService {

    private(set) var cachedTags: [TagMapping] = []

    private let cacheURL: URL

    init() {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        cacheURL = documents.appendingPathComponent("tag_cache.json")
        loadFromDisk()
    }

    // MARK: - Public

    func cacheTag(_ mapping: TagMapping) {
        if let index = cachedTags.firstIndex(where: { $0.tagId == mapping.tagId }) {
            cachedTags[index] = mapping
        } else {
            cachedTags.append(mapping)
        }
        saveToDisk()
    }

    func lookup(tagId: String) -> TagMapping? {
        cachedTags.first { $0.tagId == tagId }
    }

    func removeTag(tagId: String) {
        cachedTags.removeAll { $0.tagId == tagId }
        saveToDisk()
    }

    // MARK: - Persistence

    private func loadFromDisk() {
        guard FileManager.default.fileExists(atPath: cacheURL.path) else { return }
        do {
            let data = try Data(contentsOf: cacheURL)
            cachedTags = try JSONDecoder().decode([TagMapping].self, from: data)
        } catch {
            // Corrupted cache — start fresh
            cachedTags = []
        }
    }

    private func saveToDisk() {
        do {
            let data = try JSONEncoder().encode(cachedTags)
            try data.write(to: cacheURL, options: .atomic)
        } catch {
            // Best-effort save; cache still lives in memory
        }
    }
}

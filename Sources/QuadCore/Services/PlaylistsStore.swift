import Foundation

/// Локальные кросс-сервисные плейлисты Quad (порт src/playlists.js).
public actor PlaylistsStore {
    private let fileURL: URL

    public init(storageDirectory: URL) {
        self.fileURL = storageDirectory.appendingPathComponent("playlists.json")
    }

    public func load() -> [CustomPlaylist] {
        (try? Data(contentsOf: fileURL))
            .flatMap { try? JSONDecoder().decode([CustomPlaylist].self, from: $0) } ?? []
    }

    private func save(_ playlists: [CustomPlaylist]) {
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(playlists) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    public func create(title: String) -> CustomPlaylist {
        let playlist = CustomPlaylist(title: title.trimmingCharacters(in: .whitespacesAndNewlines))
        var all = load()
        all.append(playlist)
        save(all)
        return playlist
    }

    public func remove(id: String) {
        save(load().filter { $0.id != id })
    }

    public func toggleTrack(playlistId: String, track: Track) -> [CustomPlaylist] {
        var all = load()
        guard let idx = all.firstIndex(where: { $0.id == playlistId }) else { return all }
        if all[idx].tracks.contains(where: { $0.key == track.key }) {
            all[idx].tracks.removeAll { $0.key == track.key }
        } else {
            all[idx].tracks.append(track)
        }
        save(all)
        return all
    }

    public func library() -> [LibraryCollection] {
        load().map { pl in
            LibraryCollection(
                provider: .quad,
                id: pl.id,
                collectionId: pl.id,
                group: .playlists,
                title: pl.title,
                count: pl.tracks.count,
                cover: pl.tracks.first?.coverMedium ?? pl.tracks.first?.cover
            )
        }
    }

    public func collection(id: String) -> [Track] {
        load().first(where: { $0.id == id })?.tracks ?? []
    }
}

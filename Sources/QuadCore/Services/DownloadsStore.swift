import Foundation

/// Хранилище оффлайн-треков Quad (порт src/downloads.js).
public actor DownloadsStore {
    public struct DownloadRecord: Codable, Sendable {
        public let track: Track
        public let fileName: String
    }

    private let metadataURL: URL
    private let musicDirectory: URL
    private let session: URLSession

    public init(storageDirectory: URL, musicDirectory: URL, session: URLSession = .shared) {
        self.metadataURL = storageDirectory.appendingPathComponent("downloads.json")
        self.musicDirectory = musicDirectory
        self.session = session
    }

    public var downloadsFolder: URL { musicDirectory }

    private func readRecords() -> [DownloadRecord] {
        (try? Data(contentsOf: metadataURL))
            .flatMap { try? JSONDecoder().decode([DownloadRecord].self, from: $0) } ?? []
    }

    private func writeRecords(_ records: [DownloadRecord]) {
        try? FileManager.default.createDirectory(at: metadataURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(records) {
            try? data.write(to: metadataURL, options: .atomic)
        }
    }

    private func fileURL(for fileName: String) -> URL {
        musicDirectory.appendingPathComponent(fileName)
    }

    private func existingRecords() -> [DownloadRecord] {
        readRecords().filter { FileManager.default.fileExists(atPath: fileURL(for: $0.fileName).path) }
    }

    public func isDownloaded(track: Track) -> Bool {
        existingRecords().contains { $0.track.key == track.key }
    }

    public func localStream(for track: Track) -> StreamInfo? {
        guard let record = existingRecords().first(where: { $0.track.key == track.key }) else { return nil }
        return StreamInfo(
            url: fileURL(for: record.fileName),
            preview: false,
            quality: "файл на диске",
            isLocal: true
        )
    }

    public func tracks() -> [Track] {
        existingRecords().reversed().map(\.track)
    }

    public func libraryCollection() -> LibraryCollection {
        LibraryCollection(
            provider: .downloads,
            id: "downloads",
            collectionId: "downloads",
            group: .downloads,
            title: "Скачанные",
            count: existingRecords().count,
            cover: existingRecords().last?.track.coverMedium
        )
    }

    private static func safeFileName(for track: Track) -> String {
        let raw = "\(track.artists) - \(track.title)"
        let invalid = CharacterSet(charactersIn: "<>:\"/\\|?*")
        let cleaned = raw.unicodeScalars.map { invalid.contains($0) ? "_" : Character($0) }
        let trimmed = String(cleaned).trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        return "\(String(trimmed.prefix(150))).mp3"
    }

    public func save(track: Track, stream: StreamInfo) async throws -> URL {
        try FileManager.default.createDirectory(at: musicDirectory, withIntermediateDirectories: true)
        let name = Self.safeFileName(for: track)
        let dest = fileURL(for: name)
        let (tempURL, response) = try await session.download(from: stream.url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw QuadError.invalidResponse("Не удалось скачать трек")
        }
        if FileManager.default.fileExists(atPath: dest.path) {
            try FileManager.default.removeItem(at: dest)
        }
        try FileManager.default.moveItem(at: tempURL, to: dest)

        var records = existingRecords().filter { $0.track.key != track.key }
        records.append(DownloadRecord(track: track, fileName: name))
        writeRecords(records)
        return dest
    }

    public func remove(track: Track) {
        var records = readRecords()
        if let rec = records.first(where: { $0.track.key == track.key }) {
            try? FileManager.default.removeItem(at: fileURL(for: rec.fileName))
        }
        records.removeAll { $0.track.key == track.key }
        writeRecords(records)
    }
}

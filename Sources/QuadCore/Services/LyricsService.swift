import Foundation

/// Парсер LRC и запасной поиск текстов через LRCLIB (порт src/lyrics.js).
public actor LyricsService {
    private static let apiURL = "https://lrclib.net/api/search"
    private static let sameLengthSeconds: Double = 3.0

    private let session: URLSession
    private var cache: [String: LyricsData?] = [:]

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public nonisolated static func parseSyncedLyrics(_ text: String) -> [LyricsLine] {
        let pattern = #"^\[(\d+):(\d+(?:\.\d+)?)\]\s*(.*)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        var lines: [LyricsLine] = []
        var idx = 0
        for rawLine in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            let range = NSRange(trimmed.startIndex..., in: trimmed)
            guard let match = regex.firstMatch(in: trimmed, range: range),
                  let minRange = Range(match.range(at: 1), in: trimmed),
                  let secRange = Range(match.range(at: 2), in: trimmed),
                  let txtRange = Range(match.range(at: 3), in: trimmed),
                  let mins = Double(trimmed[minRange]),
                  let secs = Double(trimmed[secRange]) else {
                continue
            }
            let lyricText = String(trimmed[txtRange])
            guard !lyricText.isEmpty else { continue }
            lines.append(LyricsLine(id: idx, time: mins * 60.0 + secs, text: lyricText))
            idx += 1
        }
        return lines
    }

    public nonisolated static func plainLines(_ text: String) -> [LyricsLine] {
        text.split(separator: "\n", omittingEmptySubsequences: false)
            .enumerated()
            .map { LyricsLine(id: $0.offset, time: nil, text: $0.element.trimmingCharacters(in: .whitespacesAndNewlines)) }
    }

    private nonisolated static func normalise(_ text: String) -> String {
        let folded = text.lowercased()
        let cleaned = folded.unicodeScalars.map { scalar -> Character in
            CharacterSet.alphanumerics.contains(scalar) ? Character(scalar) : " "
        }
        return String(cleaned)
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }

    private nonisolated static func withoutVersion(_ title: String) -> String {
        let pattern = #"\s*[(\[].*?[)\]]\s*"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return title }
        let range = NSRange(title.startIndex..., in: title)
        return regex.stringByReplacingMatches(in: title, range: range, withTemplate: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    struct LrcLibItem: Decodable {
        let trackName: String?
        let artistName: String?
        let duration: Double?
        let plainLyrics: String?
        let syncedLyrics: String?
    }

    nonisolated static func pickLyrics(results: [LrcLibItem], track: Track) -> LyricsData? {
        let artists = track.artistList.map { normalise($0.name) }
        let title = normalise(track.title)
        let original = normalise(withoutVersion(track.title))
        let seconds = track.durationSeconds

        let sameArtist = results.filter { item in
            let hasText = (item.plainLyrics?.isEmpty == false) || (item.syncedLyrics?.isEmpty == false)
            guard hasText, let artistName = item.artistName else { return false }
            let normArtist = normalise(artistName)
            return artists.contains { !$0.isEmpty && normArtist.contains($0) }
        }

        func toLyrics(_ item: LrcLibItem, useTimings: Bool) -> LyricsData {
            if useTimings, let synced = item.syncedLyrics {
                return LyricsData(synced: true, lines: parseSyncedLyrics(synced), writers: [], source: "LRCLIB")
            }
            let raw: String
            if let plain = item.plainLyrics, !plain.isEmpty {
                raw = plain
            } else if let synced = item.syncedLyrics {
                raw = synced.replacingOccurrences(of: #"^\[[^\]]*\]\s*"#, with: "", options: [.regularExpression])
            } else {
                raw = ""
            }
            return LyricsData(synced: false, lines: plainLines(raw), writers: [], source: "LRCLIB")
        }

        let exact = sameArtist.filter { normalise($0.trackName ?? "") == title }
        if let timed = exact.first(where: { item in
            guard item.syncedLyrics?.isEmpty == false, let duration = item.duration else { return false }
            return abs(duration - seconds) <= sameLengthSeconds
        }) {
            return toLyrics(timed, useTimings: true)
        }
        if let firstExact = exact.first {
            return toLyrics(firstExact, useTimings: false)
        }
        if let sameSong = sameArtist.first(where: { normalise($0.trackName ?? "") == original }) {
            return toLyrics(sameSong, useTimings: false)
        }
        return nil
    }

    private func search(query: String) async throws -> [LrcLibItem] {
        var components = URLComponents(string: Self.apiURL)!
        components.queryItems = [URLQueryItem(name: "q", value: query)]
        var request = URLRequest(url: components.url!, timeoutInterval: 8)
        request.setValue("Quad music player", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw QuadError.invalidResponse("LRCLIB недоступен")
        }
        return try JSONDecoder().decode([LrcLibItem].self, from: data)
    }

    public func find(track: Track) async throws -> LyricsData? {
        if let cached = cache[track.key] {
            return cached
        }
        let artist = track.artistList.first?.name ?? ""
        var found = Self.pickLyrics(results: try await search(query: "\(artist) \(track.title)"), track: track)
        let original = Self.withoutVersion(track.title)
        if found == nil && original != track.title {
            found = Self.pickLyrics(results: try await search(query: "\(artist) \(original)"), track: track)
        }
        cache[track.key] = found
        return found
    }
}

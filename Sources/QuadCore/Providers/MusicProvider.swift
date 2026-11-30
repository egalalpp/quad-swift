import Foundation

public protocol MusicProvider: Sendable {
    var id: MusicProviderID { get }
    var name: String { get }

    func isConnected() async -> Bool
    func status() async -> ProviderStatus
    func logout() async

    func search(text: String) async throws -> SearchResults
    func artist(artistId: String) async throws -> ArtistDetail
    func artistNeighbours(artistId: String) async throws -> ArtistNeighbours
    func similarTracks(trackId: String) async throws -> [Track]
    func discover() async throws -> [Track]

    func likedIds() async throws -> [String]
    func setLiked(trackId: String, liked: Bool) async throws
    func library() async throws -> [LibraryCollection]
    func collection(collectionId: String, offset: Int) async throws -> CollectionPage
    func randomTracks(count: Int, skip: Set<String>) async throws -> [Track]

    func lyrics(trackId: String, kind: LyricsKind) async throws -> LyricsData?
    func streamUrl(trackId: String) async throws -> StreamInfo
}

public extension MusicProvider {
    func discover() async throws -> [Track] { [] }
    func lyrics(trackId: String, kind: LyricsKind) async throws -> LyricsData? { nil }
}

/// Удобный хелпер для извлечения значений из динамического JSON.
enum JSONHelper {
    static func object(_ data: Data) throws -> [String: Any] {
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw QuadError.invalidResponse("Ожидался JSON-объект")
        }
        return obj
    }

    static func array(_ data: Data) throws -> [Any] {
        guard let arr = try JSONSerialization.jsonObject(with: data) as? [Any] else {
            throw QuadError.invalidResponse("Ожидался JSON-массив")
        }
        return arr
    }

    static func stringId(_ value: Any?) -> String? {
        if let str = value as? String { return str }
        if let num = value as? NSNumber { return num.stringValue }
        return nil
    }

    static func intValue(_ value: Any?) -> Int? {
        if let i = value as? Int { return i }
        if let d = value as? Double { return Int(d) }
        if let s = value as? String { return Int(s) }
        return nil
    }
}

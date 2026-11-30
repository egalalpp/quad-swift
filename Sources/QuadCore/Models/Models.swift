import Foundation

public enum MusicProviderID: String, Codable, Hashable, Sendable, CaseIterable, Identifiable {
    case yandex
    case soundcloud
    case quad
    case downloads

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .yandex: "Яндекс Музыка"
        case .soundcloud: "SoundCloud"
        case .quad: "Quad"
        case .downloads: "Скачанные"
        }
    }

    public var isRemoteService: Bool {
        self == .yandex || self == .soundcloud
    }
}

public struct ArtistRef: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

public enum LyricsKind: String, Codable, Hashable, Sendable {
    case sync
    case text
}

public struct Track: Codable, Hashable, Sendable, Identifiable {
    public let provider: MusicProviderID
    public let providerName: String
    public let id: String
    public let title: String
    public let artists: String
    public let artistList: [ArtistRef]
    public let durationMs: Int
    public let cover: URL?
    public let coverMedium: URL?
    public let coverLarge: URL?
    public let album: String?
    public let albumId: String?
    public let year: Int?
    public let genre: String?
    public let label: String?
    public let explicit: Bool
    public let lyrics: LyricsKind?
    public let page: URL?
    public let canDownload: Bool
    public var why: String?
    public var fromSeed: Bool

    public var key: String { "\(provider.rawValue):\(id)" }
    public var durationSeconds: TimeInterval { Double(durationMs) / 1000.0 }

    public init(
        provider: MusicProviderID,
        providerName: String? = nil,
        id: String,
        title: String,
        artists: String,
        artistList: [ArtistRef],
        durationMs: Int,
        cover: URL? = nil,
        coverMedium: URL? = nil,
        coverLarge: URL? = nil,
        album: String? = nil,
        albumId: String? = nil,
        year: Int? = nil,
        genre: String? = nil,
        label: String? = nil,
        explicit: Bool = false,
        lyrics: LyricsKind? = nil,
        page: URL? = nil,
        canDownload: Bool = true,
        why: String? = nil,
        fromSeed: Bool = false
    ) {
        self.provider = provider
        self.providerName = providerName ?? provider.displayName
        self.id = id
        self.title = title
        self.artists = artists
        self.artistList = artistList
        self.durationMs = durationMs
        self.cover = cover
        self.coverMedium = coverMedium
        self.coverLarge = coverLarge
        self.album = album
        self.albumId = albumId
        self.year = year
        self.genre = genre
        self.label = label
        self.explicit = explicit
        self.lyrics = lyrics
        self.page = page
        self.canDownload = canDownload
        self.why = why
        self.fromSeed = fromSeed
    }

    public func with(why: String? = nil, fromSeed: Bool? = nil) -> Track {
        var copy = self
        if let why { copy.why = why }
        if let fromSeed { copy.fromSeed = fromSeed }
        return copy
    }
}

public struct ArtistItem: Codable, Hashable, Sendable, Identifiable {
    public let provider: MusicProviderID
    public let id: String
    public let collectionId: String
    public let title: String
    public let subtitle: String
    public let cover: URL?

    public init(provider: MusicProviderID, id: String, collectionId: String, title: String, subtitle: String, cover: URL?) {
        self.provider = provider
        self.id = id
        self.collectionId = collectionId
        self.title = title
        self.subtitle = subtitle
        self.cover = cover
    }
}

public struct AlbumItem: Codable, Hashable, Sendable, Identifiable {
    public let provider: MusicProviderID
    public let id: String
    public let collectionId: String
    public let title: String
    public let subtitle: String
    public let cover: URL?

    public init(provider: MusicProviderID, id: String, collectionId: String, title: String, subtitle: String, cover: URL?) {
        self.provider = provider
        self.id = id
        self.collectionId = collectionId
        self.title = title
        self.subtitle = subtitle
        self.cover = cover
    }
}

public struct ArtistDetail: Codable, Hashable, Sendable {
    public let artist: ArtistItem
    public let albums: [AlbumItem]
    public let similar: [ArtistItem]

    public init(artist: ArtistItem, albums: [AlbumItem], similar: [ArtistItem]) {
        self.artist = artist
        self.albums = albums
        self.similar = similar
    }
}

public enum CollectionGroup: String, Codable, Hashable, Sendable {
    case liked
    case downloads
    case playlists
    case albums
    case collections
}

public struct LibraryCollection: Codable, Hashable, Sendable, Identifiable {
    public let provider: MusicProviderID
    public let id: String
    public let collectionId: String
    public let group: CollectionGroup
    public let title: String
    public let count: Int
    public let cover: URL?

    public var uniqueKey: String { "\(provider.rawValue):\(collectionId)" }

    public init(
        provider: MusicProviderID,
        id: String,
        collectionId: String? = nil,
        group: CollectionGroup,
        title: String,
        count: Int,
        cover: URL? = nil
    ) {
        self.provider = provider
        self.id = id
        self.collectionId = collectionId ?? id
        self.group = group
        self.title = title
        self.count = count
        self.cover = cover
    }
}

public struct CollectionPage: Sendable {
    public let tracks: [Track]
    public let nextOffset: Int?

    public init(tracks: [Track], nextOffset: Int?) {
        self.tracks = tracks
        self.nextOffset = nextOffset
    }
}

public enum SearchBest: Hashable, Sendable {
    case track(Track)
    case artist(ArtistItem)
    case album(AlbumItem)
}

public struct SearchResults: Hashable, Sendable {
    public let best: SearchBest?
    public let tracks: [Track]
    public let artists: [ArtistItem]
    public let albums: [AlbumItem]

    public static let empty = SearchResults(best: nil, tracks: [], artists: [], albums: [])

    public init(best: SearchBest?, tracks: [Track], artists: [ArtistItem], albums: [AlbumItem]) {
        self.best = best
        self.tracks = tracks
        self.artists = artists
        self.albums = albums
    }
}

public struct StreamInfo: Hashable, Sendable {
    public let url: URL
    public let preview: Bool
    public let quality: String
    public let isLocal: Bool

    public init(url: URL, preview: Bool = false, quality: String, isLocal: Bool = false) {
        self.url = url
        self.preview = preview
        self.quality = quality
        self.isLocal = isLocal
    }
}

public struct LyricsLine: Codable, Hashable, Sendable, Identifiable {
    public let id: Int
    public let time: TimeInterval?
    public let text: String

    public init(id: Int, time: TimeInterval?, text: String) {
        self.id = id
        self.time = time
        self.text = text
    }
}

public struct LyricsData: Codable, Hashable, Sendable {
    public let synced: Bool
    public let lines: [LyricsLine]
    public let writers: [String]
    public let source: String?

    public init(synced: Bool, lines: [LyricsLine], writers: [String] = [], source: String? = nil) {
        self.synced = synced
        self.lines = lines
        self.writers = writers
        self.source = source
    }
}

public struct ProviderStatus: Hashable, Sendable, Identifiable {
    public let id: MusicProviderID
    public let name: String
    public let connected: Bool
    public let account: String?
    public let hasSubscription: Bool?

    public init(
        id: MusicProviderID,
        name: String? = nil,
        connected: Bool,
        account: String? = nil,
        hasSubscription: Bool? = nil
    ) {
        self.id = id
        self.name = name ?? id.displayName
        self.connected = connected
        self.account = account
        self.hasSubscription = hasSubscription
    }
}

public struct CustomPlaylist: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public var title: String
    public var tracks: [Track]

    public init(id: String = UUID().uuidString, title: String, tracks: [Track] = []) {
        self.id = id
        self.title = title
        self.tracks = tracks
    }
}

public enum WaveMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case familiar
    case mix
    case discover

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .familiar: "Любимое"
        case .mix: "Микс"
        case .discover: "Новое"
        }
    }

    public var iconName: String {
        switch self {
        case .familiar: "heart.fill"
        case .mix: "sparkles"
        case .discover: "safari.fill"
        }
    }
}

public enum WaveEra: String, Codable, CaseIterable, Sendable, Identifiable {
    case fresh
    case tens
    case older

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .fresh: "Свежее"
        case .tens: "2010-е"
        case .older: "До 2010"
        }
    }

    public func matches(year: Int, currentYear: Int) -> Bool {
        switch self {
        case .fresh: year >= currentYear - 2
        case .tens: year >= 2010 && year < 2020
        case .older: year < 2010
        }
    }
}

public struct WaveFilters: Codable, Hashable, Sendable {
    public var genre: String?
    public var era: WaveEra?

    public var isActive: Bool { genre != nil || era != nil }

    public init(genre: String? = nil, era: WaveEra? = nil) {
        self.genre = genre
        self.era = era
    }
}

public enum WaveEventType: String, Codable, Hashable, Sendable {
    case like
    case finish
    case skip
}

public struct WaveEvent: Codable, Hashable, Sendable {
    public let key: String
    public let title: String
    public let artists: [String]
    public let genre: String?
    public let type: WaveEventType
    public let heard: Double?
    public let at: TimeInterval // milliseconds since 1970 (matches Quad JS)

    public init(key: String, title: String, artists: [String], genre: String?, type: WaveEventType, heard: Double?, at: TimeInterval) {
        self.key = key
        self.title = title
        self.artists = artists
        self.genre = genre
        self.type = type
        self.heard = heard
        self.at = at
    }
}

public struct DislikedTrack: Codable, Hashable, Sendable, Identifiable {
    public var id: String { key }
    public let key: String
    public let title: String
    public let label: String
    public let artists: [String]
    public let genre: String?
    public let at: TimeInterval

    public init(key: String, title: String, label: String, artists: [String], genre: String?, at: TimeInterval) {
        self.key = key
        self.title = title
        self.label = label
        self.artists = artists
        self.genre = genre
        self.at = at
    }
}

public struct ArtistNeighbours: Sendable {
    public let popular: [Track]
    public let similarArtistIds: [String]

    public init(popular: [Track], similarArtistIds: [String]) {
        self.popular = popular
        self.similarArtistIds = similarArtistIds
    }
}

public struct SoundCloudCredentials: Codable, Hashable, Sendable {
    public let token: String
    public let clientId: String
    public let cookieHeader: String?

    public init(token: String, clientId: String, cookieHeader: String? = nil) {
        self.token = token
        self.clientId = clientId
        self.cookieHeader = cookieHeader
    }
}

public enum QuadError: LocalizedError, Sendable {
    case notConnected(MusicProviderID)
    case unexpectedHost(String)
    case httpStatus(MusicProviderID, Int)
    case invalidResponse(String)
    case noPlayableStream(String)

    public var errorDescription: String? {
        switch self {
        case .notConnected(let id): "\(id.displayName) не подключён"
        case .unexpectedHost(let host): "Неожиданный адрес: \(host)"
        case .httpStatus(let id, let status): "\(id.displayName) ответил \(status)"
        case .invalidResponse(let detail): detail
        case .noPlayableStream(let detail): detail
        }
    }
}

import CryptoKit
import Foundation

/// Неофициальный клиент Яндекс Музыки — точный порт src/providers/yandex.js.
public actor YandexMusicProvider: MusicProvider {
    public nonisolated let id: MusicProviderID = .yandex
    public nonisolated let name: String = "Яндекс Музыка"

    public static let apiURL = "https://api.music.yandex.net"
    public static let authURL = URL(string: "https://oauth.yandex.ru/authorize?response_type=token&client_id=23cabbbdc6cd418abb4b39c32c41195d")!
    private static let downloadSalt = "XGRlBW9FXlekgbPrRHuSiA"
    private static let lyricsSignKey = "p93jhgh689SBReK6ghtw62"
    private static let lyricsClient = "YandexMusicAndroid/24023621"
    private static let rateLimitDelaysNs: [UInt64] = [600_000_000, 1_800_000_000]
    private static let pageSize = 100

    private let tokens: any TokenStoring
    private let session: URLSession

    private var accountUid: String?
    private var likedTrackIds: [String]?
    private var openCollectionId: String?
    private var openCollectionTrackIds: [String] = []

    public init(tokens: any TokenStoring, session: URLSession = .shared) {
        self.tokens = tokens
        self.session = session
    }

    public func saveToken(_ token: String) async throws {
        try await tokens.write(providerId: id, token: token)
        accountUid = nil
        likedTrackIds = nil
        openCollectionId = nil
        openCollectionTrackIds = []
    }

    public nonisolated static func extractToken(from url: URL) -> String? {
        let raw = url.absoluteString
        guard let regex = try? NSRegularExpression(pattern: #"[#&]access_token=([^&]+)"#),
              let match = regex.firstMatch(in: raw, range: NSRange(raw.startIndex..., in: raw)),
              let range = Range(match.range(at: 1), in: raw) else {
            return nil
        }
        return String(raw[range]).removingPercentEncoding
    }

    // MARK: - HTTP

    private func assertYandexHost(_ url: URL) throws {
        guard let host = url.host?.lowercased(), host.hasSuffix(".yandex.net") else {
            throw QuadError.unexpectedHost(url.absoluteString)
        }
    }

    private func request(
        url: URL,
        method: String = "GET",
        headers: [String: String] = [:],
        body: Data? = nil
    ) async throws -> Data {
        try assertYandexHost(url)
        let token = await tokens.read(providerId: id)

        var req = URLRequest(url: url, timeoutInterval: 10)
        req.httpMethod = method
        req.setValue("ru", forHTTPHeaderField: "Accept-Language")
        if let token {
            req.setValue("OAuth \(token)", forHTTPHeaderField: "Authorization")
        }
        for (k, v) in headers {
            req.setValue(v, forHTTPHeaderField: k)
        }
        req.httpBody = body

        var (data, response) = try await session.data(for: req)
        var statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0

        for delay in Self.rateLimitDelaysNs where statusCode == 429 {
            try? await Task.sleep(nanoseconds: delay)
            (data, response) = try await session.data(for: req)
            statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
        }

        if statusCode == 401, token != nil {
            await tokens.remove(providerId: id)
            accountUid = nil
        }
        guard (200..<300).contains(statusCode) else {
            throw QuadError.httpStatus(id, statusCode)
        }
        return data
    }

    private func getResult(_ path: String) async throws -> Any {
        guard let url = URL(string: Self.apiURL + path) else {
            throw QuadError.invalidResponse("Некорректный адрес: \(path)")
        }
        let data = try await request(url: url)
        let json = try JSONHelper.object(data)
        guard let result = json["result"] else {
            throw QuadError.invalidResponse("Пустой ответ от Яндекс Музыки")
        }
        return result
    }

    // MARK: - Account

    public func isConnected() async -> Bool {
        await tokens.read(providerId: id) != nil
    }

    public func status() async -> ProviderStatus {
        guard await isConnected() else {
            return ProviderStatus(id: id, connected: false)
        }
        do {
            guard let result = try await getResult("/account/status") as? [String: Any],
                  let account = result["account"] as? [String: Any] else {
                return ProviderStatus(id: id, connected: await isConnected())
            }
            accountUid = JSONHelper.stringId(account["uid"])
            let display = (account["displayName"] as? String) ?? (account["login"] as? String)
            let hasPlus = (result["plus"] as? [String: Any])?["hasPlus"] as? Bool ?? false
            return ProviderStatus(id: id, connected: true, account: display, hasSubscription: hasPlus)
        } catch {
            return ProviderStatus(id: id, connected: await isConnected())
        }
    }

    public func logout() async {
        await tokens.remove(providerId: id)
        accountUid = nil
        likedTrackIds = nil
        openCollectionId = nil
        openCollectionTrackIds = []
    }

    private func uid() async throws -> String {
        if let accountUid { return accountUid }
        guard let result = try await getResult("/account/status") as? [String: Any],
              let account = result["account"] as? [String: Any],
              let found = JSONHelper.stringId(account["uid"]) else {
            throw QuadError.notConnected(id)
        }
        accountUid = found
        return found
    }

    // MARK: - Mapping

    private nonisolated static func coverUrl(_ uri: String?, size: String) -> URL? {
        guard let uri, !uri.isEmpty else { return nil }
        return URL(string: "https://\(uri.replacingOccurrences(of: "%%", with: size))")
    }

    private nonisolated static func lyricsKind(_ info: [String: Any]?) -> LyricsKind? {
        if info?["hasAvailableSyncLyrics"] as? Bool == true { return .sync }
        if info?["hasAvailableTextLyrics"] as? Bool == true { return .text }
        return nil
    }

    private nonisolated static func toTrack(_ raw: [String: Any]) -> Track? {
        guard let trackId = JSONHelper.stringId(raw["id"]),
              let baseTitle = raw["title"] as? String else { return nil }
        let version = raw["version"] as? String
        let title = (version?.isEmpty == false) ? "\(baseTitle) (\(version!))" : baseTitle

        let rawArtists = (raw["artists"] as? [[String: Any]]) ?? []
        let artistList = rawArtists.compactMap { item -> ArtistRef? in
            guard let aId = JSONHelper.stringId(item["id"]), let aName = item["name"] as? String else { return nil }
            return ArtistRef(id: aId, name: aName)
        }
        let artistsStr = artistList.map(\.name).joined(separator: ", ")

        let album = (raw["albums"] as? [[String: Any]])?.first
        let albumId = JSONHelper.stringId(album?["id"])
        let coverUri = raw["coverUri"] as? String

        var labelName: String?
        if let labels = album?["labels"] as? [Any], let firstLabel = labels.first {
            if let str = firstLabel as? String { labelName = str }
            else if let dict = firstLabel as? [String: Any] { labelName = dict["name"] as? String }
        }

        let pageURL: URL? = albumId.flatMap { URL(string: "https://music.yandex.ru/album/\($0)/track/\(trackId)") }

        return Track(
            provider: .yandex,
            id: trackId,
            title: title,
            artists: artistsStr.isEmpty ? "Неизвестный исполнитель" : artistsStr,
            artistList: artistList,
            durationMs: JSONHelper.intValue(raw["durationMs"]) ?? 0,
            cover: coverUrl(coverUri, size: "200x200"),
            coverMedium: coverUrl(coverUri, size: "400x400"),
            coverLarge: coverUrl(coverUri, size: "1000x1000"),
            album: album?["title"] as? String,
            albumId: albumId,
            year: JSONHelper.intValue(album?["year"]),
            genre: album?["genre"] as? String,
            label: labelName,
            explicit: (raw["contentWarning"] as? String) == "explicit",
            lyrics: lyricsKind(raw["lyricsInfo"] as? [String: Any]),
            page: pageURL,
            canDownload: true
        )
    }

    private nonisolated static func toTracks(_ list: Any?) -> [Track] {
        guard let arr = list as? [[String: Any]] else { return [] }
        return arr.compactMap { item in
            if item["available"] as? Bool == false { return nil }
            return toTrack(item)
        }
    }

    private nonisolated static func toArtist(_ raw: [String: Any]) -> ArtistItem? {
        guard let aId = JSONHelper.stringId(raw["id"]), let aName = raw["name"] as? String else { return nil }
        let coverUri = (raw["cover"] as? [String: Any])?["uri"] as? String ?? (raw["ogImage"] as? String)
        return ArtistItem(
            provider: .yandex,
            id: aId,
            collectionId: "artist:\(aId)",
            title: aName,
            subtitle: "Исполнитель",
            cover: coverUrl(coverUri, size: "400x400")
        )
    }

    private nonisolated static func toAlbum(_ raw: [String: Any]) -> AlbumItem? {
        guard let alId = JSONHelper.stringId(raw["id"]), let title = raw["title"] as? String else { return nil }
        let artists = ((raw["artists"] as? [[String: Any]]) ?? []).compactMap { $0["name"] as? String }.joined(separator: ", ")
        let year = JSONHelper.intValue(raw["year"]).map(String.init)
        let subtitle = [artists.isEmpty ? nil : artists, year].compactMap { $0 }.joined(separator: " · ")
        return AlbumItem(
            provider: .yandex,
            id: alId,
            collectionId: "album:\(alId)",
            title: title,
            subtitle: subtitle,
            cover: coverUrl(raw["coverUri"] as? String, size: "400x400")
        )
    }

    // MARK: - Search & Discovery

    public func search(text: String) async throws -> SearchResults {
        var components = URLComponents(string: Self.apiURL + "/search")!
        components.queryItems = [
            URLQueryItem(name: "text", value: text),
            URLQueryItem(name: "type", value: "all"),
            URLQueryItem(name: "page", value: "0"),
            URLQueryItem(name: "nocorrect", value: "false")
        ]
        let data = try await request(url: components.url!)
        let root = try JSONHelper.object(data)
        guard let result = root["result"] as? [String: Any] else { return .empty }

        var best: SearchBest?
        if let bestObj = result["best"] as? [String: Any],
           let kind = bestObj["type"] as? String,
           let bestRes = bestObj["result"] as? [String: Any] {
            switch kind {
            case "track": best = Self.toTrack(bestRes).map { .track($0) }
            case "artist": best = Self.toArtist(bestRes).map { .artist($0) }
            case "album": best = Self.toAlbum(bestRes).map { .album($0) }
            default: break
            }
        }

        let tracks = Self.toTracks((result["tracks"] as? [String: Any])?["results"])
        let artists = (((result["artists"] as? [String: Any])?["results"] as? [[String: Any]]) ?? []).compactMap(Self.toArtist)
        let albums = (((result["albums"] as? [String: Any])?["results"] as? [[String: Any]]) ?? []).compactMap(Self.toAlbum)

        return SearchResults(best: best, tracks: tracks, artists: artists, albums: albums)
    }

    public func artist(artistId: String) async throws -> ArtistDetail {
        let encoded = artistId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? artistId
        guard let result = try await getResult("/artists/\(encoded)/brief-info") as? [String: Any],
              let artistObj = result["artist"] as? [String: Any],
              let baseArtist = Self.toArtist(artistObj) else {
            throw QuadError.invalidResponse("Не удалось загрузить артиста")
        }
        let listeners = JSONHelper.intValue((result["stats"] as? [String: Any])?["lastMonthListeners"])
        let subtitle: String
        if let listeners {
            let formatter = NumberFormatter()
            formatter.numberStyle = .decimal
            formatter.locale = Locale(identifier: "ru_RU")
            subtitle = "Слушателей за месяц: \(formatter.string(from: NSNumber(value: listeners)) ?? "\(listeners)")"
        } else {
            subtitle = "Исполнитель"
        }
        let enriched = ArtistItem(
            provider: baseArtist.provider,
            id: baseArtist.id,
            collectionId: baseArtist.collectionId,
            title: baseArtist.title,
            subtitle: subtitle,
            cover: baseArtist.cover
        )
        let albums = ((result["albums"] as? [[String: Any]]) ?? []).compactMap(Self.toAlbum)
        let similar = ((result["similarArtists"] as? [[String: Any]]) ?? []).compactMap(Self.toArtist)
        return ArtistDetail(artist: enriched, albums: albums, similar: similar)
    }

    public func artistNeighbours(artistId: String) async throws -> ArtistNeighbours {
        let encoded = artistId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? artistId
        guard let result = try await getResult("/artists/\(encoded)/brief-info") as? [String: Any] else {
            return ArtistNeighbours(popular: [], similarArtistIds: [])
        }
        let popular = Self.toTracks(result["popularTracks"])
        let similar = ((result["similarArtists"] as? [[String: Any]]) ?? []).compactMap { JSONHelper.stringId($0["id"]) }
        return ArtistNeighbours(popular: popular, similarArtistIds: similar)
    }

    public func similarTracks(trackId: String) async throws -> [Track] {
        let encoded = trackId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? trackId
        guard let result = try await getResult("/tracks/\(encoded)/similar") as? [String: Any] else { return [] }
        return Self.toTracks(result["similarTracks"])
    }

    // MARK: - Likes & Library

    private func fetchLikesRaw() async throws -> [[String: Any]] {
        let user = try await uid()
        guard let result = try await getResult("/users/\(user)/likes/tracks") as? [String: Any],
              let lib = result["library"] as? [String: Any],
              let tracks = lib["tracks"] as? [[String: Any]] else {
            return []
        }
        return tracks
    }

    public func likedIds() async throws -> [String] {
        let ids = try await collectionTrackIds(collectionId: "liked")
        likedTrackIds = ids
        return ids.map { $0.split(separator: ":").first.map(String.init) ?? $0 }
    }

    public func setLiked(trackId: String, liked: Bool) async throws {
        let user = try await uid()
        let action = liked ? "add-multiple" : "remove"
        guard let url = URL(string: "\(Self.apiURL)/users/\(user)/likes/tracks/\(action)") else { return }
        var comps = URLComponents()
        comps.queryItems = [URLQueryItem(name: "track-ids", value: trackId)]
        let body = comps.percentEncodedQuery?.data(using: .utf8)
        _ = try await request(
            url: url,
            method: "POST",
            headers: ["Content-Type": "application/x-www-form-urlencoded"],
            body: body
        )
        likedTrackIds = nil
    }

    public func library() async throws -> [LibraryCollection] {
        let user = try await uid()
        async let likesData = request(url: URL(string: "\(Self.apiURL)/users/\(user)/likes/tracks")!)
        async let playlistsData = request(url: URL(string: "\(Self.apiURL)/users/\(user)/playlists/list")!)
        async let likedAlbumsData = try? request(url: URL(string: "\(Self.apiURL)/users/\(user)/likes/albums?rich=true")!)
        async let likedPlaylistsData = try? request(url: URL(string: "\(Self.apiURL)/users/\(user)/likes/playlists")!)

        let likesObj = try JSONHelper.object(try await likesData)["result"] as? [String: Any]
        let likes = ((likesObj?["library"] as? [String: Any])?["tracks"] as? [[String: Any]]) ?? []
        let playlists = (try JSONHelper.object(try await playlistsData)["result"] as? [[String: Any]]) ?? []
        let likedAlbums = ((await likedAlbumsData).flatMap { try? JSONHelper.object($0)["result"] } as? [[String: Any]]) ?? []
        let likedPlaylists = ((await likedPlaylistsData).flatMap { try? JSONHelper.object($0)["result"] } as? [[String: Any]]) ?? []

        var result: [LibraryCollection] = [
            LibraryCollection(
                provider: .yandex,
                id: "liked",
                collectionId: "liked",
                group: .liked,
                title: "Мне нравится",
                count: likes.count,
                cover: nil
            )
        ]

        for pl in playlists {
            guard let kind = JSONHelper.stringId(pl["kind"]),
                  let title = pl["title"] as? String else { continue }
            let coverUri = (pl["cover"] as? [String: Any])?["uri"] as? String ?? (pl["ogImage"] as? String)
            result.append(LibraryCollection(
                provider: .yandex,
                id: kind,
                collectionId: kind,
                group: .playlists,
                title: title,
                count: JSONHelper.intValue(pl["trackCount"]) ?? 0,
                cover: Self.coverUrl(coverUri, size: "400x400")
            ))
        }

        let sortedAlbums = likedAlbums.sorted {
            (($0["timestamp"] as? String) ?? "") > (($1["timestamp"] as? String) ?? "")
        }
        for entry in sortedAlbums {
            guard let album = entry["album"] as? [String: Any],
                  album["available"] as? Bool != false,
                  let alId = JSONHelper.stringId(album["id"]),
                  let title = album["title"] as? String else { continue }
            let colId = "album:\(alId)"
            let group: CollectionGroup = (album["type"] as? String) == "compilation" ? .collections : .albums
            result.append(LibraryCollection(
                provider: .yandex,
                id: colId,
                collectionId: colId,
                group: group,
                title: title,
                count: JSONHelper.intValue(album["trackCount"]) ?? 0,
                cover: Self.coverUrl(album["coverUri"] as? String, size: "400x400")
            ))
        }

        let sortedPlaylists = likedPlaylists.sorted {
            (($0["timestamp"] as? String) ?? "") > (($1["timestamp"] as? String) ?? "")
        }
        for entry in sortedPlaylists {
            guard let pl = entry["playlist"] as? [String: Any],
                  let owner = JSONHelper.stringId(pl["uid"]),
                  let kind = JSONHelper.stringId(pl["kind"]),
                  let title = pl["title"] as? String else { continue }
            let colId = "playlist:\(owner):\(kind)"
            let coverUri = (pl["cover"] as? [String: Any])?["uri"] as? String ?? (pl["ogImage"] as? String)
            result.append(LibraryCollection(
                provider: .yandex,
                id: colId,
                collectionId: colId,
                group: .collections,
                title: title,
                count: JSONHelper.intValue(pl["trackCount"]) ?? 0,
                cover: Self.coverUrl(coverUri, size: "400x400")
            ))
        }

        return result
    }

    private func collectionTrackIds(collectionId: String) async throws -> [String] {
        let parts = collectionId.split(separator: ":").map(String.init)
        if parts.first == "artist", parts.count >= 2 {
            let encoded = parts[1].addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? parts[1]
            let res = try await getResult("/artists/\(encoded)/tracks?page=0&page-size=\(Self.pageSize)") as? [String: Any]
            let tracks = (res?["tracks"] as? [[String: Any]]) ?? []
            return tracks.compactMap { JSONHelper.stringId($0["id"]) }
        }
        if parts.first == "album", parts.count >= 2 {
            let encoded = parts[1].addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? parts[1]
            let res = try await getResult("/albums/\(encoded)/with-tracks") as? [String: Any]
            let volumes = (res?["volumes"] as? [[[String: Any]]]) ?? []
            return volumes.flatMap { $0 }.compactMap { JSONHelper.stringId($0["id"]) }
        }
        if parts.first == "playlist", parts.count >= 3 {
            let owner = parts[1].addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? parts[1]
            let kind = parts[2].addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? parts[2]
            let pl = try await getResult("/users/\(owner)/playlists/\(kind)") as? [String: Any]
            let tracks = (pl?["tracks"] as? [[String: Any]]) ?? []
            return tracks.compactMap { JSONHelper.stringId($0["id"]) }
        }
        if collectionId == "liked" {
            let likes = try await fetchLikesRaw()
            return likes.compactMap { item in
                guard let tId = JSONHelper.stringId(item["id"]) else { return nil }
                if let alId = JSONHelper.stringId(item["albumId"]) { return "\(tId):\(alId)" }
                return tId
            }
        }
        let user = try await uid()
        let encoded = collectionId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? collectionId
        let pl = try await getResult("/users/\(user)/playlists/\(encoded)") as? [String: Any]
        let tracks = (pl?["tracks"] as? [[String: Any]]) ?? []
        return tracks.compactMap { JSONHelper.stringId($0["id"]) }
    }

    private func tracksById(_ trackIds: [String]) async throws -> [Track] {
        guard !trackIds.isEmpty else { return [] }
        guard let url = URL(string: Self.apiURL + "/tracks") else { return [] }
        var comps = URLComponents()
        comps.queryItems = [
            URLQueryItem(name: "track-ids", value: trackIds.joined(separator: ",")),
            URLQueryItem(name: "with-positions", value: "false")
        ]
        let data = try await request(
            url: url,
            method: "POST",
            headers: ["Content-Type": "application/x-www-form-urlencoded"],
            body: comps.percentEncodedQuery?.data(using: .utf8)
        )
        let json = try JSONHelper.object(data)
        return Self.toTracks(json["result"])
    }

    public func collection(collectionId: String, offset: Int) async throws -> CollectionPage {
        if offset == 0 || openCollectionId != collectionId {
            openCollectionId = collectionId
            openCollectionTrackIds = try await collectionTrackIds(collectionId: collectionId)
        }
        guard offset < openCollectionTrackIds.count else {
            return CollectionPage(tracks: [], nextOffset: nil)
        }
        let end = min(offset + Self.pageSize, openCollectionTrackIds.count)
        let slice = Array(openCollectionTrackIds[offset..<end])
        let tracks = try await tracksById(slice)
        return CollectionPage(tracks: tracks, nextOffset: end < openCollectionTrackIds.count ? end : nil)
    }

    public func randomTracks(count: Int, skip: Set<String>) async throws -> [Track] {
        if likedTrackIds == nil {
            likedTrackIds = try await collectionTrackIds(collectionId: "liked")
        }
        var pool = (likedTrackIds ?? []).filter { entry in
            let bareId = entry.split(separator: ":").first.map(String.init) ?? entry
            return !skip.contains("\(id.rawValue):\(bareId)")
        }
        let picked = min(count, pool.count)
        guard picked > 0 else { return [] }
        for i in 0..<picked {
            let j = Int.random(in: i..<pool.count)
            pool.swapAt(i, j)
        }
        return try await tracksById(Array(pool.prefix(picked)))
    }

    // MARK: - Lyrics & Stream

    public func lyrics(trackId: String, kind: LyricsKind) async throws -> LyricsData? {
        let synced = kind == .sync
        let timestamp = Int(Date().timeIntervalSince1970)
        let keyData = Data(Self.lyricsSignKey.utf8)
        let messageData = Data("\(trackId)\(timestamp)".utf8)
        let mac = HMAC<SHA256>.authenticationCode(for: messageData, using: SymmetricKey(data: keyData))
        let sign = Data(mac).base64EncodedString()

        let encoded = trackId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? trackId
        var comps = URLComponents(string: "\(Self.apiURL)/tracks/\(encoded)/lyrics")!
        comps.queryItems = [
            URLQueryItem(name: "format", value: synced ? "LRC" : "TEXT"),
            URLQueryItem(name: "timeStamp", value: String(timestamp)),
            URLQueryItem(name: "sign", value: sign)
        ]
        let data = try await request(
            url: comps.url!,
            headers: ["X-Yandex-Music-Client": Self.lyricsClient]
        )
        let json = try JSONHelper.object(data)
        guard let result = json["result"] as? [String: Any],
              let downloadUrlStr = result["downloadUrl"] as? String,
              let downloadUrl = URL(string: downloadUrlStr) else {
            return nil
        }
        try assertYandexHost(downloadUrl)
        let (fileData, fileResp) = try await session.data(from: downloadUrl)
        guard let http = fileResp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let text = String(data: fileData, encoding: .utf8) else {
            return nil
        }
        let writers = (result["writers"] as? [String]) ?? []
        let lines = synced ? LyricsService.parseSyncedLyrics(text) : LyricsService.plainLines(text)
        return LyricsData(synced: synced, lines: lines, writers: writers, source: "Яндекс Музыка")
    }

    public func streamUrl(trackId: String) async throws -> StreamInfo {
        let encoded = trackId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? trackId
        guard let options = try await getResult("/tracks/\(encoded)/download-info") as? [[String: Any]] else {
            throw QuadError.noPlayableStream("Нет данных о потоке")
        }

        let mp3Options = options
            .filter { ($0["codec"] as? String) == "mp3" }
            .sorted { a, b in
                let aPreview = (a["preview"] as? Bool) ?? false
                let bPreview = (b["preview"] as? Bool) ?? false
                if aPreview != bPreview { return !aPreview }
                return (JSONHelper.intValue(a["bitrateInKbps"]) ?? 0) > (JSONHelper.intValue(b["bitrateInKbps"]) ?? 0)
            }

        guard let best = mp3Options.first,
              let infoUrlStr = best["downloadInfoUrl"] as? String,
              let infoUrl = URL(string: infoUrlStr) else {
            throw QuadError.noPlayableStream("Для трека нет mp3")
        }

        let xmlData = try await request(url: infoUrl)
        guard let xml = String(data: xmlData, encoding: .utf8) else {
            throw QuadError.invalidResponse("Неожиданный XML загрузки")
        }

        func xmlField(_ tag: String) -> String? {
            let pattern = "<\(tag)>([^<]*)</\(tag)>"
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: xml, range: NSRange(xml.startIndex..., in: xml)),
                  let range = Range(match.range(at: 1), in: xml) else { return nil }
            return String(xml[range])
        }

        guard let host = xmlField("host"),
              let path = xmlField("path"),
              let ts = xmlField("ts"),
              let s = xmlField("s"),
              !path.isEmpty else {
            throw QuadError.invalidResponse("Неожиданный ответ с данными загрузки")
        }

        let signInput = Self.downloadSalt + String(path.dropFirst()) + s
        let digest = Insecure.MD5.hash(data: Data(signInput.utf8))
        let sign = digest.map { String(format: "%02x", $0) }.joined()

        guard let finalURL = URL(string: "https://\(host)/get-mp3/\(sign)/\(ts)\(path)") else {
            throw QuadError.invalidResponse("Некорректный адрес потока")
        }
        let preview = (best["preview"] as? Bool) ?? false
        let bitrate = JSONHelper.intValue(best["bitrateInKbps"]) ?? 0
        return StreamInfo(url: finalURL, preview: preview, quality: "mp3 \(bitrate) кбит/с", isLocal: false)
    }
}

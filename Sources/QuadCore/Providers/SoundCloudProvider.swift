import Foundation

/// Неофициальный клиент SoundCloud v2 — точный порт src/providers/soundcloud.js + soundcloud-map.js.
public actor SoundCloudProvider: MusicProvider {
    public nonisolated let id: MusicProviderID = .soundcloud
    public nonisolated let name: String = "SoundCloud"

    public static let apiHost = "api-v2.soundcloud.com"
    public static let apiURL = "https://api-v2.soundcloud.com"
    public static let loginURL = URL(string: "https://soundcloud.com/signin")!
    private static let trendingPath = "/charts?kind=trending&genre=soundcloud:genres:all-music&limit=50"
    private static let rateLimitDelaysNs: [UInt64] = [800_000_000, 2_000_000_000]
    private static let pageSize = 100
    private static let maxLikes = 5000
    private static let tracksPerRequest = 50

    private let tokens: any TokenStoring
    private let session: URLSession

    private var accountUser: [String: Any]?
    private var likesCache: [Track]?
    private var openCollectionId: String?
    private var openCollectionTracks: [Track] = []

    public init(tokens: any TokenStoring, session: URLSession = .shared) {
        self.tokens = tokens
        self.session = session
    }

    public func saveCredentials(_ creds: SoundCloudCredentials) async throws {
        let data = try JSONEncoder().encode(creds)
        guard let str = String(data: data, encoding: .utf8) else { return }
        try await tokens.write(providerId: id, token: str)
        forget()
    }

    private func forget() {
        accountUser = nil
        likesCache = nil
        openCollectionId = nil
        openCollectionTracks = []
    }

    private func credentials() async -> SoundCloudCredentials? {
        guard let raw = await tokens.read(providerId: id),
              let data = raw.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(SoundCloudCredentials.self, from: data)
    }

    // MARK: - HTTP

    private func buildURL(target: String, clientId: String) throws -> URL {
        let base = target.hasPrefix("http") ? target : (Self.apiURL + target)
        guard var comps = URLComponents(string: base) else {
            throw QuadError.invalidResponse("Некорректный адрес SoundCloud: \(target)")
        }
        guard comps.host?.lowercased() == Self.apiHost else {
            throw QuadError.unexpectedHost(comps.host ?? target)
        }
        var items = comps.queryItems ?? []
        items.removeAll { $0.name == "client_id" }
        items.append(URLQueryItem(name: "client_id", value: clientId))
        comps.queryItems = items
        guard let url = comps.url else {
            throw QuadError.invalidResponse("Не удалось собрать URL SoundCloud")
        }
        return url
    }

    private func request(target: String, method: String = "GET") async throws -> Data {
        guard let saved = await credentials() else {
            throw QuadError.notConnected(id)
        }
        let url = try buildURL(target: target, clientId: saved.clientId)
        var req = URLRequest(url: url, timeoutInterval: 15)
        req.httpMethod = method
        req.setValue("OAuth \(saved.token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Accept")

        var (data, response) = try await session.data(for: req)
        var status = (response as? HTTPURLResponse)?.statusCode ?? 0

        for delay in Self.rateLimitDelaysNs where status == 429 {
            try? await Task.sleep(nanoseconds: delay)
            (data, response) = try await session.data(for: req)
            status = (response as? HTTPURLResponse)?.statusCode ?? 0
        }

        if status == 401 {
            await tokens.remove(providerId: id)
            forget()
        }
        guard (200..<300).contains(status) else {
            throw QuadError.httpStatus(id, status)
        }
        return data
    }

    private func getJson(_ target: String) async throws -> [String: Any] {
        try JSONHelper.object(try await request(target: target))
    }

    private func getJsonArray(_ target: String) async throws -> [[String: Any]] {
        let raw = try JSONHelper.array(try await request(target: target))
        return raw.compactMap { $0 as? [String: Any] }
    }

    private func allPages(_ target: String, limit: Int) async throws -> [[String: Any]] {
        var items: [[String: Any]] = []
        var next: String? = target
        while let url = next, items.count < limit {
            let page = try await getJson(url)
            let batch = (page["collection"] as? [[String: Any]]) ?? []
            items.append(contentsOf: batch)
            next = page["next_href"] as? String
        }
        return items
    }

    private func writeRequest(target: String, method: String) async throws -> Int {
        guard let saved = await credentials() else {
            throw QuadError.notConnected(id)
        }
        let url = try buildURL(target: target, clientId: saved.clientId)
        var req = URLRequest(url: url, timeoutInterval: 15)
        req.httpMethod = method
        req.setValue("OAuth \(saved.token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("https://soundcloud.com", forHTTPHeaderField: "Origin")
        req.setValue("https://soundcloud.com/", forHTTPHeaderField: "Referer")
        if let cookies = saved.cookieHeader, !cookies.isEmpty {
            req.setValue(cookies, forHTTPHeaderField: "Cookie")
        }

        var (_, response) = try await session.data(for: req)
        var status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 429 {
            try? await Task.sleep(nanoseconds: Self.rateLimitDelaysNs[1])
            (_, response) = try await session.data(for: req)
            status = (response as? HTTPURLResponse)?.statusCode ?? 0
        }
        return status
    }

    // MARK: - Account

    public func isConnected() async -> Bool {
        await credentials() != nil
    }

    private func me() async throws -> [String: Any] {
        if let accountUser { return accountUser }
        let user = try await getJson("/me")
        accountUser = user
        return user
    }

    public func status() async -> ProviderStatus {
        guard await isConnected() else {
            return ProviderStatus(id: id, connected: false)
        }
        do {
            let user = try await me()
            return ProviderStatus(id: id, connected: true, account: user["username"] as? String)
        } catch {
            return ProviderStatus(id: id, connected: await isConnected())
        }
    }

    public func logout() async {
        await tokens.remove(providerId: id)
        forget()
    }

    // MARK: - Mapping (soundcloud-map.js)

    private nonisolated static func coverUrl(_ item: [String: Any], size: String) -> URL? {
        let user = item["user"] as? [String: Any]
        guard let raw = (item["artwork_url"] as? String)
            ?? (item["avatar_url"] as? String)
            ?? (user?["avatar_url"] as? String) else { return nil }
        let replaced = raw.replacingOccurrences(
            of: #"-(large|t\d+x\d+|crop)\."#,
            with: "-\(size).",
            options: [.regularExpression]
        )
        return URL(string: replaced)
    }

    private nonisolated static func yearOf(_ track: [String: Any]) -> Int? {
        let dateStr = (track["release_date"] as? String)
            ?? (track["display_date"] as? String)
            ?? (track["created_at"] as? String)
        guard let dateStr, dateStr.count >= 4 else { return nil }
        return Int(dateStr.prefix(4))
    }

    nonisolated static func pickTranscoding(_ transcodings: [[String: Any]]) -> [String: Any]? {
        let open = transcodings.filter { item in
            let proto = (item["format"] as? [String: Any])?["protocol"] as? String
            return proto == "hls" || proto == "progressive"
        }
        let full = open.filter { ($0["snipped"] as? Bool) != true }
        let list = full.isEmpty ? open : full

        func rank(_ item: [String: Any]) -> Int {
            let format = item["format"] as? [String: Any]
            let proto = format?["protocol"] as? String
            let mime = format?["mime_type"] as? String ?? ""
            let quality = item["quality"] as? String
            return (proto == "progressive" ? 2 : 0)
                + (quality == "hq" ? 4 : 0)
                + (mime.contains("mp4") ? 1 : 0)
        }
        return list.sorted { rank($0) > rank($1) }.first
    }

    private nonisolated static func qualityOf(_ transcoding: [String: Any]) -> String {
        let format = transcoding["format"] as? [String: Any]
        let mime = format?["mime_type"] as? String ?? ""
        let proto = format?["protocol"] as? String ?? ""
        let codec = mime.contains("mpeg") ? "mp3" : "aac"
        return "\(codec) \(proto == "hls" ? "поток" : "файл")"
    }

    private nonisolated static func isPlayable(_ track: [String: Any]) -> Bool {
        guard let title = track["title"] as? String, !title.isEmpty,
              (track["policy"] as? String) != "BLOCK" else { return false }
        guard let media = track["media"] as? [String: Any],
              let transcodings = media["transcodings"] as? [[String: Any]] else {
            return true
        }
        return pickTranscoding(transcodings) != nil
    }

    private nonisolated static func toTrack(_ track: [String: Any]) -> Track? {
        guard isPlayable(track),
              let tId = JSONHelper.stringId(track["id"]),
              let title = track["title"] as? String else { return nil }
        let user = track["user"] as? [String: Any]
        let pub = track["publisher_metadata"] as? [String: Any]
        let artist = (user?["username"] as? String) ?? (pub?["artist"] as? String) ?? "Неизвестный автор"
        let artistId = JSONHelper.stringId(user?["id"] ?? track["user_id"]) ?? "0"
        let duration = JSONHelper.intValue(track["full_duration"]) ?? JSONHelper.intValue(track["duration"]) ?? 0
        let genre = (track["genre"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)

        return Track(
            provider: .soundcloud,
            id: tId,
            title: title,
            artists: artist,
            artistList: [ArtistRef(id: artistId, name: artist)],
            durationMs: duration,
            cover: coverUrl(track, size: "t200x200"),
            coverMedium: coverUrl(track, size: "t300x300"),
            coverLarge: coverUrl(track, size: "t500x500"),
            album: pub?["album_title"] as? String,
            albumId: nil,
            year: yearOf(track),
            genre: genre?.isEmpty == false ? genre!.lowercased() : nil,
            label: track["label_name"] as? String,
            explicit: false,
            lyrics: nil,
            page: (track["permalink_url"] as? String).flatMap(URL.init(string:)),
            canDownload: false
        )
    }

    private nonisolated static func toTracks(_ list: [[String: Any]]) -> [Track] {
        list.compactMap(toTrack)
    }

    private nonisolated static func toArtist(_ user: [String: Any]) -> ArtistItem? {
        guard let uId = JSONHelper.stringId(user["id"]),
              let name = user["username"] as? String else { return nil }
        return ArtistItem(
            provider: .soundcloud,
            id: uId,
            collectionId: "artist:\(uId)",
            title: name,
            subtitle: "Исполнитель",
            cover: coverUrl(user, size: "t300x300")
        )
    }

    private nonisolated static func toAlbum(_ playlist: [String: Any]) -> AlbumItem? {
        guard let pId = JSONHelper.stringId(playlist["id"]),
              let title = playlist["title"] as? String else { return nil }
        let user = playlist["user"] as? [String: Any]
        return AlbumItem(
            provider: .soundcloud,
            id: "playlist:\(pId)",
            collectionId: "playlist:\(pId)",
            title: title,
            subtitle: (user?["username"] as? String) ?? "",
            cover: coverUrl(playlist, size: "t300x300")
        )
    }

    private nonisolated static func toLibraryItem(_ entry: [String: Any]) -> LibraryCollection? {
        let playlist = (entry["playlist"] as? [String: Any]) ?? (entry["system_playlist"] as? [String: Any])
        guard let playlist, let title = playlist["title"] as? String else { return nil }
        let isSystem = entry["system_playlist"] != nil
        let rawId = JSONHelper.stringId(isSystem ? (playlist["urn"] ?? playlist["id"]) : playlist["id"])
        guard let rawId else { return nil }
        let colId = isSystem ? "system:\(rawId)" : "playlist:\(rawId)"
        let type = (entry["type"] as? String) ?? ""
        let isAlbum = (playlist["is_album"] as? Bool) == true

        let group: CollectionGroup
        if type.contains("album") || isAlbum { group = .albums }
        else if isSystem || type.contains("like") { group = .collections }
        else { group = .playlists }

        let count = JSONHelper.intValue(playlist["track_count"]) ?? ((playlist["tracks"] as? [Any])?.count ?? 0)
        return LibraryCollection(
            provider: .soundcloud,
            id: colId,
            collectionId: colId,
            group: group,
            title: title,
            count: count,
            cover: coverUrl(playlist, size: "t300x300")
        )
    }

    // MARK: - Search & Discovery

    public func search(text: String) async throws -> SearchResults {
        let q = text.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? text
        async let tracksData = request(target: "/search/tracks?q=\(q)&limit=20")
        async let usersData = request(target: "/search/users?q=\(q)&limit=10")
        async let albumsData = try? request(target: "/search/albums?q=\(q)&limit=10")

        let tracksJson = try JSONHelper.object(try await tracksData)
        let usersJson = try JSONHelper.object(try await usersData)
        let albumsJson = (await albumsData).flatMap { try? JSONHelper.object($0) }

        let tracks = Self.toTracks((tracksJson["collection"] as? [[String: Any]]) ?? [])
        let artists = ((usersJson["collection"] as? [[String: Any]]) ?? []).compactMap(Self.toArtist)
        let albums = ((albumsJson?["collection"] as? [[String: Any]]) ?? []).compactMap(Self.toAlbum)
        return SearchResults(best: nil, tracks: tracks, artists: artists, albums: albums)
    }

    public func artist(artistId: String) async throws -> ArtistDetail {
        let key = artistId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? artistId
        async let userData = request(target: "/users/\(key)")
        async let albumsData = try? request(target: "/users/\(key)/albums?limit=20")
        async let relatedData = try? request(target: "/users/\(key)/relatedartists?limit=12")

        let user = try JSONHelper.object(try await userData)
        guard let base = Self.toArtist(user) else {
            throw QuadError.invalidResponse("Не удалось загрузить профиль SoundCloud")
        }
        let followers = JSONHelper.intValue(user["followers_count"])
        let subtitle: String
        if let followers {
            let fmt = NumberFormatter()
            fmt.numberStyle = .decimal
            fmt.locale = Locale(identifier: "ru_RU")
            subtitle = "Подписчиков: \(fmt.string(from: NSNumber(value: followers)) ?? "\(followers)")"
        } else {
            subtitle = "Исполнитель"
        }
        let enriched = ArtistItem(
            provider: base.provider,
            id: base.id,
            collectionId: base.collectionId,
            title: base.title,
            subtitle: subtitle,
            cover: base.cover
        )
        let albumsJson = (await albumsData).flatMap { try? JSONHelper.object($0) }
        let relatedJson = (await relatedData).flatMap { try? JSONHelper.object($0) }
        let albums = ((albumsJson?["collection"] as? [[String: Any]]) ?? []).compactMap(Self.toAlbum)
        let similar = ((relatedJson?["collection"] as? [[String: Any]]) ?? []).compactMap(Self.toArtist)
        return ArtistDetail(artist: enriched, albums: albums, similar: similar)
    }

    public func artistNeighbours(artistId: String) async throws -> ArtistNeighbours {
        let key = artistId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? artistId
        async let topData = request(target: "/users/\(key)/toptracks?limit=20")
        async let relatedData = try? request(target: "/users/\(key)/relatedartists?limit=12")
        let top = try JSONHelper.object(try await topData)
        let related = (await relatedData).flatMap { try? JSONHelper.object($0) }
        let popular = Self.toTracks((top["collection"] as? [[String: Any]]) ?? [])
        let similarIds = ((related?["collection"] as? [[String: Any]]) ?? []).compactMap { JSONHelper.stringId($0["id"]) }
        return ArtistNeighbours(popular: popular, similarArtistIds: similarIds)
    }

    public func similarTracks(trackId: String) async throws -> [Track] {
        let key = trackId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? trackId
        let json = try await getJson("/tracks/\(key)/related?limit=25")
        return Self.toTracks((json["collection"] as? [[String: Any]]) ?? [])
    }

    public func discover() async throws -> [Track] {
        let json = try await getJson(Self.trendingPath)
        let items = (json["collection"] as? [[String: Any]]) ?? []
        let tracks = items.compactMap { $0["track"] as? [String: Any] }
        return Self.toTracks(tracks)
    }

    // MARK: - Likes & Library

    private func likedTracks() async throws -> [Track] {
        if let likesCache { return likesCache }
        let user = try await me()
        guard let userId = JSONHelper.stringId(user["id"]) else { return [] }
        let items = try await allPages("/users/\(userId)/track_likes?limit=200&linked_partitioning=1", limit: Self.maxLikes)
        let parsed = Self.toTracks(items.compactMap { $0["track"] as? [String: Any] })
        likesCache = parsed
        return parsed
    }

    public func likedIds() async throws -> [String] {
        (try await likedTracks()).map(\.id)
    }

    public func setLiked(trackId: String, liked: Bool) async throws {
        let user = try await me()
        guard let userId = JSONHelper.stringId(user["id"]) else { throw QuadError.notConnected(id) }
        let encoded = trackId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? trackId
        let method = liked ? "PUT" : "DELETE"
        let status = try await writeRequest(target: "/users/\(userId)/track_likes/\(encoded)", method: method)
        if !(200..<300).contains(status) && !(method == "DELETE" && status == 404) {
            throw QuadError.httpStatus(id, status)
        }
        if var cache = likesCache {
            if !liked {
                cache.removeAll { $0.id == trackId }
                likesCache = cache
            } else if !cache.contains(where: { $0.id == trackId }) {
                if let raw = try? await getJson("/tracks/\(encoded)"), let track = Self.toTrack(raw) {
                    likesCache = [track] + cache
                } else {
                    likesCache = nil
                }
            }
        }
        if openCollectionId == "liked" {
            openCollectionId = nil
            openCollectionTracks = []
        }
    }

    private func libraryItemsParsed() async -> [LibraryCollection] {
        let raw = (try? await allPages("/me/library/all?limit=200&linked_partitioning=1", limit: Self.maxLikes)) ?? []
        return raw.compactMap(Self.toLibraryItem)
    }

    public func library() async throws -> [LibraryCollection] {
        async let likesTask = likedTracks()
        async let itemsTask = libraryItemsParsed()
        let liked = try await likesTask
        let items = await itemsTask
        return [
            LibraryCollection(
                provider: .soundcloud,
                id: "liked",
                collectionId: "liked",
                group: .liked,
                title: "Лайки SoundCloud",
                count: liked.count,
                cover: nil
            )
        ] + items
    }

    private func fillTracks(_ stubs: [[String: Any]]) async throws -> [Track] {
        let missingIds = stubs.filter { $0["title"] == nil }.compactMap { JSONHelper.stringId($0["id"]) }
        var found: [String: [String: Any]] = [:]
        var idx = 0
        while idx < missingIds.count {
            let chunk = Array(missingIds[idx..<min(idx + Self.tracksPerRequest, missingIds.count)])
            let batch = try await getJsonArray("/tracks?ids=\(chunk.joined(separator: ","))")
            for item in batch {
                if let itemId = JSONHelper.stringId(item["id"]) {
                    found[itemId] = item
                }
            }
            idx += Self.tracksPerRequest
        }
        let merged = stubs.map { stub -> [String: Any] in
            if let sId = JSONHelper.stringId(stub["id"]), let full = found[sId] { return full }
            return stub
        }
        return Self.toTracks(merged)
    }

    private func loadCollection(collectionId: String) async throws -> [Track] {
        if collectionId == "liked" { return try await likedTracks() }
        let parts = collectionId.split(separator: ":", maxSplits: 1).map(String.init)
        let kind = parts.first ?? ""
        let rest = parts.count > 1 ? parts[1] : collectionId
        let key = rest.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? rest

        if kind == "artist" {
            let json = try await getJson("/users/\(key)/toptracks?limit=\(Self.pageSize)")
            return Self.toTracks((json["collection"] as? [[String: Any]]) ?? [])
        }
        if kind == "system" {
            let json = try await getJson("/system-playlists/\(key)")
            return try await fillTracks((json["tracks"] as? [[String: Any]]) ?? [])
        }
        let json = try await getJson("/playlists/\(key)?representation=full")
        return try await fillTracks((json["tracks"] as? [[String: Any]]) ?? [])
    }

    public func collection(collectionId: String, offset: Int) async throws -> CollectionPage {
        if offset == 0 || openCollectionId != collectionId {
            openCollectionId = collectionId
            openCollectionTracks = try await loadCollection(collectionId: collectionId)
        }
        guard offset < openCollectionTracks.count else {
            return CollectionPage(tracks: [], nextOffset: nil)
        }
        let end = min(offset + Self.pageSize, openCollectionTracks.count)
        return CollectionPage(
            tracks: Array(openCollectionTracks[offset..<end]),
            nextOffset: end < openCollectionTracks.count ? end : nil
        )
    }

    public func randomTracks(count: Int, skip: Set<String>) async throws -> [Track] {
        var pool = try await likedTracks().filter { !skip.contains($0.key) }
        pool.shuffle()
        return Array(pool.prefix(count))
    }

    // MARK: - Stream

    public func streamUrl(trackId: String) async throws -> StreamInfo {
        let key = trackId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? trackId
        let track = try await getJson("/tracks/\(key)")
        let transcodings = ((track["media"] as? [String: Any])?["transcodings"] as? [[String: Any]]) ?? []
        guard let transcoding = Self.pickTranscoding(transcodings),
              let transcodingUrlStr = transcoding["url"] as? String,
              var comps = URLComponents(string: transcodingUrlStr) else {
            throw QuadError.noPlayableStream("У трека нет открытого потока")
        }
        if let auth = track["track_authorization"] as? String {
            var items = comps.queryItems ?? []
            items.append(URLQueryItem(name: "track_authorization", value: auth))
            comps.queryItems = items
        }
        guard let target = comps.url?.absoluteString else {
            throw QuadError.noPlayableStream("Некорректная ссылка потока")
        }
        let resolved = try await getJson(target)
        guard let streamStr = resolved["url"] as? String, let streamURL = URL(string: streamStr) else {
            throw QuadError.noPlayableStream("SoundCloud не вернул ссылку потока")
        }
        return StreamInfo(
            url: streamURL,
            preview: (transcoding["snipped"] as? Bool) ?? false,
            quality: Self.qualityOf(transcoding),
            isLocal: false
        )
    }
}

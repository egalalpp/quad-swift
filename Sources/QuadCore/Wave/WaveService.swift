import Foundation

/// Сервис «Моей волны» — хранит историю, дизлайки, кэш вкуса и собирает партии треков.
public actor WaveService {
    private static let historyLimit = 3000
    private static let tasteLifetimeSec: TimeInterval = 20 * 60
    private static let seedTracks = 5
    private static let seedArtists = 2
    private static let neighbourArtists = 3
    private static let familiarTracks = 30
    private static let warmSeedsLimit = 3
    private static let warmWindowMs: Double = 3 * 24 * 60 * 60 * 1000
    private static let topGenresLimit = 8

    private struct CachedTaste {
        let fetchedAt: Date
        let tracks: [Track]
        let keys: [String]
    }

    private let storageDirectory: URL
    private var eventsCache: [WaveEvent]?
    private var dislikesCache: [DislikedTrack]?
    private var tastes: [MusicProviderID: CachedTaste] = [:]

    public init(storageDirectory: URL) {
        self.storageDirectory = storageDirectory
    }

    private var historyFile: URL { storageDirectory.appendingPathComponent("wave-history.json") }
    private var dislikesFile: URL { storageDirectory.appendingPathComponent("wave-dislikes.json") }

    private func ensureDir() {
        try? FileManager.default.createDirectory(at: storageDirectory, withIntermediateDirectories: true)
    }

    public func loadEvents() -> [WaveEvent] {
        if let eventsCache { return eventsCache }
        let loaded = (try? Data(contentsOf: historyFile))
            .flatMap { try? JSONDecoder().decode([WaveEvent].self, from: $0) } ?? []
        eventsCache = loaded
        return loaded
    }

    public func loadDislikes() -> [DislikedTrack] {
        if let dislikesCache { return dislikesCache }
        let loaded = (try? Data(contentsOf: dislikesFile))
            .flatMap { try? JSONDecoder().decode([DislikedTrack].self, from: $0) } ?? []
        dislikesCache = loaded
        return loaded
    }

    public func recordEvent(track: Track, type: WaveEventType, heard: Double? = nil) {
        var list = loadEvents()
        list.append(WaveEvent(
            key: track.key,
            title: track.title,
            artists: WaveAlgorithm.artistKeys(for: track),
            genre: track.genre,
            type: type,
            heard: heard,
            at: Date().timeIntervalSince1970 * 1000.0
        ))
        let trimmed = Array(list.suffix(Self.historyLimit))
        eventsCache = trimmed
        ensureDir()
        if let data = try? JSONEncoder().encode(trimmed) {
            try? data.write(to: historyFile, options: .atomic)
        }
    }

    public func dislike(track: Track) {
        var list = loadDislikes()
        if list.contains(where: { $0.key == track.key }) { return }
        list.append(DislikedTrack(
            key: track.key,
            title: track.title,
            label: track.artists,
            artists: WaveAlgorithm.artistKeys(for: track),
            genre: track.genre,
            at: Date().timeIntervalSince1970 * 1000.0
        ))
        saveDislikes(list)
    }

    public func undislike(key: String) {
        let filtered = loadDislikes().filter { $0.key != key }
        saveDislikes(filtered)
    }

    public func dislikedKeys() -> Set<String> {
        Set(loadDislikes().map(\.key))
    }

    public func forgetTaste() {
        tastes.removeAll()
    }

    private func saveDislikes(_ list: [DislikedTrack]) {
        dislikesCache = list
        ensureDir()
        if let data = try? JSONEncoder().encode(list) {
            try? data.write(to: dislikesFile, options: .atomic)
        }
    }

    // MARK: - Taste & Candidates

    private func tasteOf(provider: any MusicProvider) async throws -> CachedTaste {
        if let cached = tastes[provider.id],
           Date().timeIntervalSince(cached.fetchedAt) < Self.tasteLifetimeSec {
            return cached
        }
        async let pageTask = provider.collection(collectionId: "liked", offset: 0)
        async let idsTask = provider.likedIds()
        let (page, ids) = try await (pageTask, idsTask)
        let taste = CachedTaste(
            fetchedAt: Date(),
            tracks: page.tracks,
            keys: ids.map { "\(provider.id.rawValue):\($0)" }
        )
        tastes[provider.id] = taste
        return taste
    }

    private func sampleRecent<T: Hashable>(_ list: [T], count: Int) -> [T] {
        guard !list.isEmpty, count > 0 else { return [] }
        var picked: [T] = []
        var seen: Set<T> = []
        let target = min(count, list.count)
        for _ in 0..<(count * 4) where picked.count < target {
            let r = Double.random(in: 0..<1)
            let idx = min(list.count - 1, Int(r * r * Double(list.count)))
            let item = list[idx]
            if seen.insert(item).inserted {
                picked.append(item)
            }
        }
        return picked
    }

    private func favouriteArtists(profile: WaveAlgorithm.TasteProfile, provider: any MusicProvider) -> [String] {
        let prefix = "\(provider.id.rawValue):"
        return profile.artists
            .filter { $0.key.hasPrefix(prefix) && $0.value > 0 }
            .sorted { $0.value > $1.value }
            .map { String($0.key.dropFirst(prefix.count)) }
    }

    private func warmSeeds(history: [WaveEvent], provider: any MusicProvider, nowMs: Double) -> [(id: String, title: String)] {
        let prefix = "\(provider.id.rawValue):"
        var seen: Set<String> = []
        var result: [(id: String, title: String)] = []
        for event in history.reversed() {
            if result.count >= Self.warmSeedsLimit { break }
            if nowMs - event.at > Self.warmWindowMs { break }
            if event.key.hasPrefix(prefix), event.type != .skip, !event.title.isEmpty, seen.insert(event.key).inserted {
                result.append((String(event.key.dropFirst(prefix.count)), event.title))
            }
        }
        return result
    }

    private func startersFor(provider: any MusicProvider, otherTracks: [Track]) async -> [Track] {
        let names = sampleRecent(Array(WaveAlgorithm.favouriteNames(from: otherTracks).prefix(30)), count: 3)
        var found: [Track] = []
        for name in names {
            if let res = try? await provider.search(text: name) {
                let matched = res.tracks
                    .filter { WaveAlgorithm.mentions($0, name: name) }
                    .prefix(6)
                    .map { $0.with(why: "Потому что любишь \(name)") }
                found.append(contentsOf: matched)
            }
        }
        if !found.isEmpty { return found }
        if let trending = try? await provider.discover() {
            return trending.map { $0.with(why: "Сейчас в тренде на \(provider.name)") }
        }
        return []
    }

    private func candidatesFrom(
        provider: any MusicProvider,
        taste: CachedTaste,
        otherLiked: [Track],
        history: [WaveEvent],
        nowMs: Double,
        profile: WaveAlgorithm.TasteProfile,
        filters: WaveFilters?
    ) async -> [Track] {
        let filtered = filters?.isActive == true
        let widen = filtered ? 2 : 1
        let familiarCount = Self.familiarTracks * (filtered ? 5 : 1)

        async let familiarTask: [Track] = (try? await provider.randomTracks(count: familiarCount, skip: [])) ?? []

        let isEmpty = taste.tracks.isEmpty
        let starters = isEmpty ? await startersFor(provider: provider, otherTracks: otherLiked) : []
        let known = isEmpty ? starters : taste.tracks
        let familiar = await familiarTask

        let matching = filtered
            ? (known + familiar).filter { WaveAlgorithm.matchesFilters($0, filters: filters, nowMs: nowMs) }
            : []
        let seedList = matching.isEmpty ? known : matching

        let favs = Array(favouriteArtists(profile: profile, provider: provider).prefix(20))
        let seedArtistIds = Array(Set(seedList.flatMap { $0.artistList.map(\.id) }))
        let artistPool = (matching.isEmpty && !favs.isEmpty) ? favs : seedArtistIds
        let chosenArtists = sampleRecent(artistPool, count: Self.seedArtists * widen)

        var popularTracks: [Track] = []
        var neighbourIds: [String] = []
        await withTaskGroup(of: ArtistNeighbours?.self) { group in
            for aId in chosenArtists {
                group.addTask { try? await provider.artistNeighbours(artistId: aId) }
            }
            for await res in group {
                if let res {
                    popularTracks.append(contentsOf: res.popular)
                    neighbourIds.append(contentsOf: res.similarArtistIds)
                }
            }
        }

        let warm = filtered ? [] : warmSeeds(history: history, provider: provider, nowMs: nowMs)
        let sampledTrackSeeds = sampleRecent(seedList, count: Self.seedTracks * widen).map { (id: $0.id, title: $0.title) }
        let allTrackSeeds = warm + sampledTrackSeeds
        let sampledNeighbours = sampleRecent(neighbourIds, count: Self.neighbourArtists)

        var extraTracks: [Track] = []
        await withTaskGroup(of: [Track].self) { group in
            for seed in allTrackSeeds {
                group.addTask {
                    let tracks = (try? await provider.similarTracks(trackId: seed.id)) ?? []
                    return tracks.map { $0.with(why: "Похоже на «\(seed.title)»") }
                }
            }
            for nId in sampledNeighbours {
                group.addTask {
                    let res = try? await provider.artistNeighbours(artistId: nId)
                    return (res?.popular ?? []).map { $0.with(why: "Рядом с твоими артистами") }
                }
            }
            for await batch in group {
                extraTracks.append(contentsOf: batch)
            }
        }

        return starters + popularTracks + extraTracks + familiar
    }

    private func candidatesFromSeed(provider: any MusicProvider, seed: Track) async -> [Track] {
        let why = "Похоже на «\(seed.title)»"
        let artistId = seed.artistList.first?.id
        let neighbour = artistId != nil ? (try? await provider.artistNeighbours(artistId: artistId!)) : nil
        let near = Array((neighbour?.similarArtistIds ?? []).prefix(Self.neighbourArtists))

        var pool = (neighbour?.popular ?? []).map { $0.with(why: why, fromSeed: true) }
        await withTaskGroup(of: [Track].self) { group in
            group.addTask {
                let tracks = (try? await provider.similarTracks(trackId: seed.id)) ?? []
                return tracks.map { $0.with(why: why, fromSeed: true) }
            }
            for nId in near {
                group.addTask {
                    let res = try? await provider.artistNeighbours(artistId: nId)
                    return (res?.popular ?? []).map { $0.with(why: why, fromSeed: true) }
                }
            }
            for await batch in group {
                pool.append(contentsOf: batch)
            }
        }
        return pool
    }

    private func explain(_ track: Track, profile: WaveAlgorithm.TasteProfile, likedKeys: Set<String>) -> String {
        if likedKeys.contains(track.key) { return "Из твоих лайков" }
        if let why = track.why, !why.isEmpty { return why }
        return WaveAlgorithm.strongestArtist(for: track, profile: profile) > 0 ? "Твой артист" : "Новое для тебя"
    }

    public func next(
        connected: [any MusicProvider],
        source: MusicProviderID? = nil,
        mode: WaveMode = .mix,
        count: Int = 12,
        exclude: Set<String> = [],
        previousArtist: String? = nil,
        filters: WaveFilters? = nil,
        seed: Track? = nil
    ) async throws -> [Track] {
        let seedProvider = seed.flatMap { s in connected.first { $0.id == s.provider } }
        let chosen: [any MusicProvider]
        if let seedProvider {
            chosen = [seedProvider]
        } else if let source, let found = connected.first(where: { $0.id == source }) {
            chosen = [found]
        } else {
            chosen = connected
        }
        guard !chosen.isEmpty else { return [] }

        let history = loadEvents()
        let disliked = loadDislikes()
        var loadedTastes: [(provider: any MusicProvider, taste: CachedTaste)] = []
        for provider in connected {
            if let taste = try? await tasteOf(provider: provider) {
                loadedTastes.append((provider, taste))
            }
        }

        let chosenIds = Set(chosen.map(\.id))
        let chosenTastes = loadedTastes.filter { chosenIds.contains($0.provider.id) }
        guard !chosenTastes.isEmpty else {
            throw QuadError.invalidResponse("Сервисы волны не ответили")
        }

        let nowMs = Date().timeIntervalSince1970 * 1000.0
        let likedTracks = chosenTastes.flatMap(\.taste.tracks)
        let likedKeys = Set(loadedTastes.flatMap(\.taste.keys))
        let scopedEvents = history.filter { event in chosenIds.contains { event.key.hasPrefix("\($0.rawValue):") } }
        let scopedDislikes = disliked.filter { d in chosenIds.contains { d.key.hasPrefix("\($0.rawValue):") } }
        let profile = WaveAlgorithm.buildProfile(likedTracks: likedTracks, events: scopedEvents, nowMs: nowMs, dislikes: scopedDislikes)

        var allCandidates: [Track] = []
        if let seedProvider, let seed {
            allCandidates = await candidatesFromSeed(provider: seedProvider, seed: seed)
        } else {
            for item in chosenTastes {
                let others = loadedTastes.filter { $0.provider.id != item.provider.id }.flatMap(\.taste.tracks)
                let batch = await candidatesFrom(
                    provider: item.provider,
                    taste: item.taste,
                    otherLiked: others,
                    history: history,
                    nowMs: nowMs,
                    profile: profile,
                    filters: filters
                )
                allCandidates.append(contentsOf: batch)
            }
        }

        let context = WaveAlgorithm.ScoringContext(
            mode: mode,
            likedKeys: likedKeys,
            history: WaveAlgorithm.historyOf(history),
            dislikes: WaveAlgorithm.dislikesOf(disliked),
            session: WaveAlgorithm.sessionOf(history, nowMs: nowMs),
            nowMs: nowMs,
            exclude: exclude,
            previousArtist: previousArtist,
            filters: seedProvider != nil ? nil : filters,
            seed: seed
        )

        let picked = WaveAlgorithm.pickBatch(candidates: allCandidates, profile: profile, context: context, count: count)
        return picked.map { $0.with(why: explain($0, profile: profile, likedKeys: likedKeys)) }
    }

    /// После лайка волна сразу подкладывает похожие, не дожидаясь следующей партии.
    public func similar(
        connected: [any MusicProvider],
        track: Track,
        count: Int = 3,
        exclude: Set<String> = []
    ) async -> [Track] {
        guard let provider = connected.first(where: { $0.id == track.provider }) else { return [] }
        let history = loadEvents()
        let disliked = loadDislikes()
        var loadedTastes: [(provider: any MusicProvider, taste: CachedTaste)] = []
        for p in connected {
            if let taste = try? await tasteOf(provider: p) {
                loadedTastes.append((p, taste))
            }
        }
        let nowMs = Date().timeIntervalSince1970 * 1000.0
        let likedTracks = loadedTastes.filter { $0.provider.id == provider.id }.flatMap(\.taste.tracks)
        let likedKeys = Set(loadedTastes.flatMap(\.taste.keys))
        let profile = WaveAlgorithm.buildProfile(likedTracks: likedTracks, events: history, nowMs: nowMs, dislikes: disliked)

        let raw = (try? await provider.similarTracks(trackId: track.id)) ?? []
        let pool = raw.map { $0.with(why: "Похоже на «\(track.title)»") }
        let context = WaveAlgorithm.ScoringContext(
            mode: .mix,
            likedKeys: likedKeys,
            history: WaveAlgorithm.historyOf(history),
            dislikes: WaveAlgorithm.dislikesOf(disliked),
            session: WaveAlgorithm.sessionOf(history, nowMs: nowMs),
            nowMs: nowMs,
            exclude: exclude,
            previousArtist: nil,
            filters: nil,
            seed: nil
        )
        return WaveAlgorithm.pickBatch(candidates: pool, profile: profile, context: context, count: count)
    }

    public func topGenres(connected: [any MusicProvider], source: MusicProviderID? = nil) async -> [String] {
        let chosen: [any MusicProvider]
        if let source, let found = connected.first(where: { $0.id == source }) {
            chosen = [found]
        } else {
            chosen = connected
        }
        var likedTracks: [Track] = []
        for p in chosen {
            if let taste = try? await tasteOf(provider: p) {
                likedTracks.append(contentsOf: taste.tracks)
            }
        }
        let nowMs = Date().timeIntervalSince1970 * 1000.0
        let profile = WaveAlgorithm.buildProfile(
            likedTracks: likedTracks,
            events: loadEvents(),
            nowMs: nowMs,
            dislikes: loadDislikes()
        )
        return profile.genres
            .sorted { $0.value > $1.value }
            .prefix(Self.topGenresLimit)
            .map(\.key)
    }
}

import Foundation

/// Алгоритм «Моей волны» Quad — точный порт src/wave/algorithm.js.
public enum WaveAlgorithm {
    static let dayMs: Double = 24 * 60 * 60 * 1000
    static let hourMs: Double = 60 * 60 * 1000

    static let eventHalfLife = 14 * dayMs
    static let likeWeight = 1.0
    static let likeRankDecay = 0.99
    static let genreShare = 0.4

    static let skipShare = 0.4
    static let earlySkipBonus = 1.0

    static let timeOfDayBoost = 0.5
    static let timeOfDayWindow = 3.0

    static let dislikeHalfLife = 180 * dayMs
    static let dislikeArtistWeight = 2.5
    static let artistBlockAt = 3
    static let artistDislikePenalty = 0.8

    static let sessionWindow = 45 * 60 * 1000.0
    static let maxSkipStreak = 3
    static let streakNovelty = 0.3
    static let streakShare = 0.1
    static let streakJitter = 0.35
    static let sessionWarm = 0.15
    static let sessionCold = 0.25
    static let sessionLimit = 0.6

    static let blockReplayHours = 6.0
    static let softReplayHours = 72.0
    static let replayPenalty = 0.6
    static let skipPenalty = 0.7
    static let artistRepeatPenalty = 0.9
    static let albumRepeatPenalty = 0.5
    static let genreRun = 2
    static let genreRunPenalty = 0.35

    static let artistScore = 1.2
    static let genreScore = 0.8
    static let seedScore = 1.4
    static let seedGenreScore = 0.4

    public struct ModeSpec: Sendable {
        public let novelty: Double
        public let jitter: Double
        public let likedShare: Double
        public let knownShare: Double
        public let freshShare: Double
    }

    public static func modeSpec(for mode: WaveMode) -> ModeSpec {
        switch mode {
        case .familiar:
            ModeSpec(novelty: -0.7, jitter: 0.5, likedShare: 0.7, knownShare: 0.2, freshShare: 0.1)
        case .mix:
            ModeSpec(novelty: 0.25, jitter: 0.7, likedShare: 0.4, knownShare: 0.3, freshShare: 0.3)
        case .discover:
            ModeSpec(novelty: 1.0, jitter: 0.8, likedShare: 0.0, knownShare: 0.2, freshShare: 0.8)
        }
    }

    public struct TasteProfile: Sendable {
        public let artists: [String: Double]
        public let genres: [String: Double]
    }

    public struct HistorySummary: Sendable {
        public let lastPlayed: [String: Double]
        public let skips: [String: Int]
    }

    public struct DislikesSummary: Sendable {
        public let tracks: Set<String>
        public let artists: [String: Int]
    }

    public struct SessionMood: Sendable {
        public let streak: Int
        public let genres: [String: Double]
    }

    public struct ScoringContext: Sendable {
        public let mode: WaveMode
        public let likedKeys: Set<String>
        public let history: HistorySummary
        public let dislikes: DislikesSummary
        public let session: SessionMood
        public let nowMs: Double
        public let exclude: Set<String>
        public let previousArtist: String?
        public let filters: WaveFilters?
        public let seed: Track?
    }

    public enum TrackKind: CaseIterable, Sendable {
        case liked
        case known
        case fresh
    }

    public static func artistKeys(for track: Track) -> [String] {
        track.artistList.map { "\(track.provider.rawValue):\($0.id)" }
    }

    private static func normalise(_ map: [String: Double]) -> [String: Double] {
        let largest = max(1.0, map.values.map(abs).max() ?? 1.0)
        return map.mapValues { $0 / largest }
    }

    private static func timeOfDayFactor(atMs: Double, nowMs: Double) -> Double {
        let cal = Calendar.current
        let atHour = cal.component(.hour, from: Date(timeIntervalSince1970: atMs / 1000.0))
        let nowHour = cal.component(.hour, from: Date(timeIntervalSince1970: nowMs / 1000.0))
        let distance = Double(abs(atHour - nowHour))
        let hours = min(distance, 24.0 - distance)
        return 1.0 + timeOfDayBoost * max(0.0, 1.0 - hours / timeOfDayWindow)
    }

    private static func baseWeight(for type: WaveEventType) -> Double {
        switch type {
        case .like: 3.0
        case .finish: 1.2
        case .skip: -1.6
        }
    }

    private static func eventWeight(_ event: WaveEvent, nowMs: Double) -> Double {
        let age = max(0.0, nowMs - event.at)
        var weight = baseWeight(for: event.type) * pow(0.5, age / eventHalfLife)
        if event.type == .skip, let heard = event.heard {
            weight *= 1.0 + earlySkipBonus * max(0.0, 1.0 - heard / skipShare)
        }
        return weight * timeOfDayFactor(atMs: event.at, nowMs: nowMs)
    }

    public static func buildProfile(
        likedTracks: [Track],
        events: [WaveEvent],
        nowMs: Double,
        dislikes: [DislikedTrack] = []
    ) -> TasteProfile {
        var artists: [String: Double] = [:]
        var genres: [String: Double] = [:]

        for (rank, track) in likedTracks.enumerated() {
            let weight = likeWeight * pow(likeRankDecay, Double(rank))
            for key in artistKeys(for: track) {
                artists[key, default: 0] += weight
            }
            if let genre = track.genre {
                genres[genre, default: 0] += weight * genreShare
            }
        }

        for event in events {
            let weight = eventWeight(event, nowMs: nowMs)
            for key in event.artists {
                artists[key, default: 0] += weight
            }
            if let genre = event.genre {
                genres[genre, default: 0] += weight * genreShare
            }
        }

        for dislike in dislikes {
            let age = max(0.0, nowMs - dislike.at)
            let weight = -dislikeArtistWeight * pow(0.5, age / dislikeHalfLife)
            for key in dislike.artists {
                artists[key, default: 0] += weight
            }
            if let genre = dislike.genre {
                genres[genre, default: 0] += weight * genreShare
            }
        }

        return TasteProfile(artists: normalise(artists), genres: normalise(genres))
    }

    public static func favouriteNames(from tracks: [Track]) -> [String] {
        var counts: [String: Int] = [:]
        for track in tracks {
            for artist in track.artistList {
                counts[artist.name, default: 0] += 1
            }
        }
        return counts.sorted { $0.value > $1.value }.map(\.key)
    }

    public static func mentions(_ track: Track, name: String) -> Bool {
        "\(track.artists) \(track.title)".lowercased().contains(name.lowercased())
    }

    public static func historyOf(_ events: [WaveEvent]) -> HistorySummary {
        var lastPlayed: [String: Double] = [:]
        var skips: [String: Int] = [:]
        for event in events {
            lastPlayed[event.key] = max(lastPlayed[event.key] ?? 0, event.at)
            if event.type == .skip {
                skips[event.key, default: 0] += 1
            }
        }
        return HistorySummary(lastPlayed: lastPlayed, skips: skips)
    }

    public static func dislikesOf(_ dislikes: [DislikedTrack]) -> DislikesSummary {
        var tracks: Set<String> = []
        var artists: [String: Int] = [:]
        for d in dislikes {
            tracks.insert(d.key)
            if let first = d.artists.first {
                artists[first, default: 0] += 1
            }
        }
        return DislikesSummary(tracks: tracks, artists: artists)
    }

    public static func sessionOf(_ events: [WaveEvent], nowMs: Double) -> SessionMood {
        let recent = events.filter { nowMs - $0.at < sessionWindow }
        var streak = 0
        for event in recent.reversed() {
            if event.type == .skip { streak += 1 } else { break }
        }
        var genres: [String: Double] = [:]
        for event in recent {
            guard let genre = event.genre else { continue }
            switch event.type {
            case .skip: genres[genre, default: 0] -= sessionCold
            case .like: genres[genre, default: 0] += sessionWarm * 2
            case .finish: genres[genre, default: 0] += sessionWarm
            }
        }
        return SessionMood(streak: min(streak, maxSkipStreak), genres: genres)
    }

    public static func matchesFilters(_ track: Track, filters: WaveFilters?, nowMs: Double) -> Bool {
        if let genre = filters?.genre, track.genre != genre { return false }
        guard let era = filters?.era else { return true }
        guard let year = track.year else { return false }
        let currentYear = Calendar.current.component(.year, from: Date(timeIntervalSince1970: nowMs / 1000.0))
        return era.matches(year: year, currentYear: currentYear)
    }

    public static func strongestArtist(for track: Track, profile: TasteProfile) -> Double {
        artistKeys(for: track)
            .map { profile.artists[$0] ?? 0 }
            .reduce(0.0) { best, val in abs(val) > abs(best) ? val : best }
    }

    public static func scoreTrack(
        _ track: Track,
        profile: TasteProfile,
        context: ScoringContext,
        random: () -> Double = { Double.random(in: 0..<1) }
    ) -> Double? {
        let key = track.key
        if context.dislikes.tracks.contains(key) { return nil }
        let mainArtist = artistKeys(for: track).first ?? ""
        let artistDislikes = context.dislikes.artists[mainArtist] ?? 0
        if artistDislikes >= artistBlockAt { return nil }

        let hours: Double
        if let last = context.history.lastPlayed[key] {
            hours = (context.nowMs - last) / hourMs
        } else {
            hours = .infinity
        }
        if hours < blockReplayHours { return nil }

        let artist = strongestArtist(for: track, profile: profile)
        let genre = track.genre.flatMap { profile.genres[$0] } ?? 0.0

        let novelty: Double
        if context.likedKeys.contains(key) { novelty = -1.0 }
        else if artist > 0 { novelty = 0.2 }
        else { novelty = 1.0 }

        let spec = modeSpec(for: context.mode)
        let streak = Double(context.session.streak)
        let noveltyPull = spec.novelty + streakNovelty * streak
        let jitter = (random() - 0.5) * spec.jitter * (1.0 + streakJitter * streak)

        let rawMood = track.genre.flatMap { context.session.genres[$0] } ?? 0.0
        let mood = max(-sessionLimit, min(sessionLimit, rawMood))
        let replay = hours < softReplayHours ? replayPenalty * (1.0 - hours / softReplayHours) : 0.0
        let skipped = Double(context.history.skips[key] ?? 0) * skipPenalty

        var seeded = 0.0
        if let seed = context.seed {
            if track.fromSeed { seeded += seedScore }
            if let g = track.genre, g == seed.genre { seeded += seedGenreScore }
        }

        return artistScore * artist
            + genreScore * genre
            + noveltyPull * novelty
            + mood
            + seeded
            - replay
            - skipped
            - artistDislikePenalty * Double(artistDislikes)
            + jitter
    }

    private static func kindOf(_ track: Track, profile: TasteProfile, context: ScoringContext) -> TrackKind {
        if context.likedKeys.contains(track.key) { return .liked }
        if context.history.lastPlayed[track.key] != nil || strongestArtist(for: track, profile: profile) > 0 {
            return .known
        }
        return .fresh
    }

    private static func sharesOf(mode: WaveMode, streak: Int) -> [TrackKind: Double] {
        let spec = modeSpec(for: mode)
        let moved = spec.likedShare * streakShare * Double(streak)
        return [
            .liked: spec.likedShare - moved,
            .known: spec.knownShare,
            .fresh: spec.freshShare + moved
        ]
    }

    public static func pickBatch(
        candidates: [Track],
        profile: TasteProfile,
        context: ScoringContext,
        count: Int,
        random: () -> Double = { Double.random(in: 0..<1) }
    ) -> [Track] {
        var seen = context.exclude
        let shares = sharesOf(mode: context.mode, streak: context.session.streak)

        struct ScoredItem {
            let track: Track
            let score: Double
            let kind: TrackKind
        }

        var scored: [ScoredItem] = []
        for track in candidates {
            if seen.contains(track.key) { continue }
            seen.insert(track.key)
            if !matchesFilters(track, filters: context.filters, nowMs: context.nowMs) { continue }

            let kind = kindOf(track, profile: profile, context: context)
            if (shares[kind] ?? 0) == 0 && context.seed == nil { continue }

            guard let score = scoreTrack(track, profile: profile, context: context, random: random) else { continue }
            scored.append(ScoredItem(track: track, score: score, kind: kind))
        }

        var batch: [Track] = []
        var kindCounts: [TrackKind: Int] = [.liked: 0, .known: 0, .fresh: 0]
        var providerCounts: [MusicProviderID: Int] = [:]
        var artistCounts: [String: Int] = [:]
        var albumCounts: [String: Int] = [:]
        var previousArtist = context.previousArtist
        var lastGenre: String?
        var genreRunCount = 0

        func valueOf(_ item: ScoredItem) -> Double {
            let mainArtist = artistKeys(for: item.track).first ?? ""
            var val = item.score - artistRepeatPenalty * Double(artistCounts[mainArtist] ?? 0)
            if let alId = item.track.albumId {
                val -= albumRepeatPenalty * Double(albumCounts[alId] ?? 0)
            }
            if genreRunCount >= genreRun, item.track.genre == lastGenre, context.filters?.genre == nil {
                val -= genreRunPenalty
            }
            return val
        }

        func bestIndex(for kind: TrackKind?) -> Int? {
            let matchingIndices = scored.indices.filter { idx in
                let item = scored[idx]
                let kindMatches = (kind == nil) || (item.kind == kind)
                let mainArtist = artistKeys(for: item.track).first
                return kindMatches && mainArtist != previousArtist
            }
            guard !matchingIndices.isEmpty else { return nil }
            let minPlayed = matchingIndices.map { providerCounts[scored[$0].track.provider] ?? 0 }.min() ?? 0
            let turnIndices = matchingIndices.filter { (providerCounts[scored[$0].track.provider] ?? 0) == minPlayed }
            return turnIndices.max { valueOf(scored[$0]) < valueOf(scored[$1]) }
        }

        while batch.count < count {
            let orderedKinds: [TrackKind?]
            if context.seed != nil {
                orderedKinds = [nil]
            } else {
                let pos = Double(batch.count + 1)
                orderedKinds = TrackKind.allCases
                    .filter { (shares[$0] ?? 0) > 0 }
                    .sorted { a, b in
                        let lagA = (shares[a] ?? 0) * pos - Double(kindCounts[a] ?? 0)
                        let lagB = (shares[b] ?? 0) * pos - Double(kindCounts[b] ?? 0)
                        return lagA > lagB
                    }
                    .map { Optional($0) }
            }

            var pickedIdx: Int?
            for kind in orderedKinds {
                if let idx = bestIndex(for: kind) {
                    pickedIdx = idx
                    break
                }
            }
            guard let idx = pickedIdx else { break }

            let item = scored.remove(at: idx)
            let mainArtist = artistKeys(for: item.track).first
            kindCounts[item.kind, default: 0] += 1
            providerCounts[item.track.provider, default: 0] += 1
            if let mainArtist { artistCounts[mainArtist, default: 0] += 1 }
            if let alId = item.track.albumId { albumCounts[alId, default: 0] += 1 }
            genreRunCount = (item.track.genre == lastGenre) ? genreRunCount + 1 : 1
            lastGenre = item.track.genre
            previousArtist = mainArtist
            batch.append(item.track)
        }

        return batch
    }
}

import Foundation
import Testing
@testable import QuadCore

@Test func yandexTokenExtraction() {
    let url = URL(string: "https://music.yandex.ru/#access_token=y0_AgAAAA12345&token_type=bearer&expires_in=31536000")!
    #expect(YandexMusicProvider.extractToken(from: url) == "y0_AgAAAA12345")

    let missing = URL(string: "https://oauth.yandex.ru/authorize?response_type=token")!
    #expect(YandexMusicProvider.extractToken(from: missing) == nil)
}

@Test func syncedLyricsParsing() {
    let lrc = """
    [00:12.50] First line
    [01:05.25] Second line
    [01:10.00]
    invalid line
    """
    let parsed = LyricsService.parseSyncedLyrics(lrc)
    #expect(parsed.count == 2)
    #expect(parsed[0].text == "First line")
    #expect(abs((parsed[0].time ?? 0) - 12.5) < 0.01)
    #expect(parsed[1].text == "Second line")
    #expect(abs((parsed[1].time ?? 0) - 65.25) < 0.01)
}

@Test func waveDiscoverExcludesLikesAndDislikes() {
    let liked = Track(
        provider: .yandex,
        id: "1",
        title: "Liked Song",
        artists: "Artist A",
        artistList: [ArtistRef(id: "a1", name: "Artist A")],
        durationMs: 180_000,
        year: 2024,
        genre: "electronic"
    )
    let fresh = Track(
        provider: .soundcloud,
        id: "2",
        title: "Fresh Song",
        artists: "Artist B",
        artistList: [ArtistRef(id: "b1", name: "Artist B")],
        durationMs: 200_000,
        year: 2025,
        genre: "electronic"
    )
    let disliked = Track(
        provider: .yandex,
        id: "3",
        title: "Bad Song",
        artists: "Artist C",
        artistList: [ArtistRef(id: "c1", name: "Artist C")],
        durationMs: 210_000,
        year: 2024,
        genre: "rock"
    )

    let now = Date().timeIntervalSince1970 * 1000
    let dislikeEntries = [
        DislikedTrack(key: disliked.key, title: disliked.title, label: disliked.artists, artists: ["yandex:c1"], genre: "rock", at: now)
    ]
    let profile = WaveAlgorithm.buildProfile(likedTracks: [liked], events: [], nowMs: now, dislikes: dislikeEntries)
    let ctx = WaveAlgorithm.ScoringContext(
        mode: .discover,
        likedKeys: [liked.key],
        history: WaveAlgorithm.historyOf([]),
        dislikes: WaveAlgorithm.dislikesOf(dislikeEntries),
        session: WaveAlgorithm.sessionOf([], nowMs: now),
        nowMs: now,
        exclude: [],
        previousArtist: nil,
        filters: nil,
        seed: nil
    )

    let batch = WaveAlgorithm.pickBatch(candidates: [liked, fresh, disliked], profile: profile, context: ctx, count: 5) { 0.5 }
    #expect(batch.count == 1)
    #expect(batch[0].key == fresh.key)
}

@Test func playlistsStoreCreateAndToggle() async throws {
    let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("quad-test-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: tempDir) }
    let store = PlaylistsStore(storageDirectory: tempDir)
    let pl = await store.create(title: "Ночной микс")
    let track = Track(
        provider: .yandex,
        id: "777",
        title: "Test Track",
        artists: "Artist",
        artistList: [ArtistRef(id: "1", name: "Artist")],
        durationMs: 120_000
    )
    let afterAdd = await store.toggleTrack(playlistId: pl.id, track: track)
    #expect(afterAdd.first?.tracks.count == 1)
    let afterRemove = await store.toggleTrack(playlistId: pl.id, track: track)
    #expect(afterRemove.first?.tracks.isEmpty == true)
}

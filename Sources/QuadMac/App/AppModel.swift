import AppKit
import Foundation
import Observation
import QuadCore
import SwiftUI

public enum QuadViewID: Hashable, Identifiable {
    case home
    case search
    case library
    case settings
    case wave
    case accounts
    case entity(QuadEntityTarget)

    public var id: String {
        switch self {
        case .home: "home"
        case .search: "search"
        case .library: "library"
        case .settings: "settings"
        case .wave: "wave"
        case .accounts: "accounts"
        case .entity(let e): "entity:\(e.id)"
        }
    }

    public var navRoot: QuadViewID {
        switch self {
        case .home, .search, .library, .settings, .wave, .accounts: self
        case .entity: .library
        }
    }

    public var title: String {
        switch self {
        case .home: "Главная"
        case .search: "Поиск"
        case .library: "Медиатека"
        case .settings: "Настройки"
        case .wave: "Моя волна"
        case .accounts: "Аккаунты"
        case .entity(let e): e.heading
        }
    }

    public var isFullBleed: Bool {
        self == .home || self == .wave
    }
}

public enum QuadEntityTarget: Hashable, Identifiable {
    case artist(ArtistItem)
    case album(AlbumItem)
    case playlist(LibraryCollection)

    public var id: String {
        switch self {
        case .artist(let a): "artist:\(a.provider.rawValue):\(a.id)"
        case .album(let a): "album:\(a.provider.rawValue):\(a.id)"
        case .playlist(let p): "playlist:\(p.uniqueKey)"
        }
    }

    public var heading: String {
        switch self {
        case .artist: "Исполнитель"
        case .album: "Альбом"
        case .playlist: "Плейлист"
        }
    }
}

public enum QuadAccent: String, CaseIterable, Identifiable {
    case white = "Белый"
    case ice = "Лёд"
    case lavender = "Лаванда"
    case mint = "Мята"
    case sand = "Песок"
    case coral = "Коралл"
    case rose = "Роза"

    public var id: String { rawValue }

    public var color: Color {
        switch self {
        case .white: Color.white
        case .ice: Color(red: 159 / 255, green: 216 / 255, blue: 255 / 255)
        case .lavender: Color(red: 199 / 255, green: 182 / 255, blue: 255 / 255)
        case .mint: Color(red: 159 / 255, green: 240 / 255, blue: 200 / 255)
        case .sand: Color(red: 255 / 255, green: 215 / 255, blue: 154 / 255)
        case .coral: Color(red: 255 / 255, green: 156 / 255, blue: 138 / 255)
        case .rose: Color(red: 255 / 255, green: 159 / 255, blue: 200 / 255)
        }
    }
}

public enum QuadBackground: String, CaseIterable, Identifiable {
    case black = "Чёрный"
    case graphite = "Графит"
    case midnight = "Полночь"
    case wine = "Вино"

    public var id: String { rawValue }

    public var color: Color {
        switch self {
        case .black: Color.black
        case .graphite: Color(red: 12 / 255, green: 12 / 255, blue: 14 / 255)
        case .midnight: Color(red: 5 / 255, green: 9 / 255, blue: 19 / 255)
        case .wine: Color(red: 14 / 255, green: 5 / 255, blue: 8 / 255)
        }
    }
}

public enum QuadDensity: String, CaseIterable, Identifiable {
    case tight = "Плотно"
    case normal = "Обычно"
    case roomy = "Просторно"

    public var id: String { rawValue }
    public var rowPad: CGFloat {
        switch self {
        case .tight: 3
        case .normal: 6
        case .roomy: 10
        }
    }
    public var coverSize: CGFloat {
        switch self {
        case .tight: 34
        case .normal: 40
        case .roomy: 48
        }
    }
}

public enum QuadWaveFX: String, CaseIterable, Identifiable {
    case full = "На всю"
    case soft = "Спокойно"
    case off = "Выключен"

    public var id: String { rawValue }
}

public struct QuadToast: Equatable {
    public let id = UUID()
    public let text: String
    public let actionLabel: String?
    public let action: (@MainActor () -> Void)?

    public static func == (lhs: QuadToast, rhs: QuadToast) -> Bool {
        lhs.id == rhs.id
    }
}

/// Извлечение доминантного цвета обложки (порт readCoverColor из appearance.js).
private enum CoverColorExtractor {
    static func extractAccent(from data: Data) -> Color? {
        guard let nsImage = NSImage(data: data),
              let cgImage = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let side = 24
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &pixels,
            width: side,
            height: side,
            bitsPerComponent: 8,
            bytesPerRow: side * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: side, height: side))

        var binWeights = [Double](repeating: 0, count: 12)
        var binHues = [Double](repeating: 0, count: 12)
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let r = Double(pixels[i]) / 255.0
            let g = Double(pixels[i + 1]) / 255.0
            let b = Double(pixels[i + 2]) / 255.0
            let hi = max(r, g, b)
            let lo = min(r, g, b)
            let l = (hi + lo) / 2.0
            let d = hi - lo
            guard d > 0.001 else { continue }
            let s = d / (1.0 - abs(2.0 * l - 1.0))
            let weight = s * (1.0 - abs(l - 0.5) * 1.7)
            guard weight > 0.12 else { continue }
            var h: Double
            if hi == r { h = ((g - b) / d).truncatingRemainder(dividingBy: 6.0); if h < 0 { h += 6 } }
            else if hi == g { h = (b - r) / d + 2.0 }
            else { h = (r - g) / d + 4.0 }
            let deg = h * 60.0
            let bin = Int(deg / 30.0) % 12
            binWeights[bin] += weight
            binHues[bin] += deg * weight
        }

        var bestBin = 0
        for i in 1..<12 where binWeights[i] > binWeights[bestBin] { bestBin = i }
        guard binWeights[bestBin] >= 6.0 else { return nil }
        let finalHue = (binHues[bestBin] / binWeights[bestBin]) / 360.0
        return Color(hue: finalHue, saturation: 0.72, brightness: 0.94)
    }
}

@MainActor
@Observable
public final class AppModel {
    // MARK: - Genre Russian Map (exact from wave.js)
    public static let genreNames: [String: String] = [
        "alternative": "Альтернатива", "bard": "Авторская", "classical": "Классика",
        "dance": "Танцевальная", "electronics": "Электроника", "folk": "Фолк",
        "foreignrap": "Зарубежный рэп", "hardrock": "Хард-рок", "house": "Хаус",
        "indie": "Инди", "jazz": "Джаз", "metal": "Метал", "phonk": "Фонк",
        "pop": "Поп", "punk": "Панк", "rap": "Рэп", "reggae": "Регги",
        "rnb": "R&B", "rock": "Рок", "rusrap": "Русский рэп", "rusrock": "Русский рок",
        "ruspop": "Русская поп-музыка", "soundtrack": "Саундтреки", "techno": "Техно"
    ]

    public static func genreDisplayName(_ genre: String) -> String {
        genreNames[genre.lowercased()] ?? genre.prefix(1).uppercased() + genre.dropFirst()
    }

    // MARK: - Equalizer Constants (exact from settings.js)
    public static let eqBands: [Int] = [60, 150, 400, 1000, 2400, 6000, 10000, 15000]
    public static let eqPresets: [(name: String, gains: [Double])] = [
        ("Ровно", [0, 0, 0, 0, 0, 0, 0, 0]),
        ("Бас", [7, 5, 2, 0, 0, 0, 0, 0]),
        ("Вокал", [-2, -1, 1, 3, 4, 2, 0, 0]),
        ("Яркий", [0, 0, 0, 1, 2, 4, 5, 6]),
        ("Ночь", [3, 2, 1, 0, -1, -2, -3, -4])
    ]

    // MARK: - Core Services
    public let tokenStore: KeychainTokenStore
    public let yandex: YandexMusicProvider
    public let soundcloud: SoundCloudProvider
    public let lyricsService: LyricsService
    public let waveService: WaveService
    public let playlistsStore: PlaylistsStore
    public let downloadsStore: DownloadsStore
    public let player: AudioPlayerEngine

    // MARK: - Navigation & Overlays
    public var currentView: QuadViewID = .home
    public var entityHistory: [QuadEntityTarget] = []
    public var entityReturnView: QuadViewID = .home
    public var authProviderSheet: MusicProviderID?
    public var showTrackPage: Bool = false
    public var playlistMenuTrack: Track? = nil
    public var toast: QuadToast? = nil

    // MARK: - Layout widths (exact Quad defaults: 184px)
    public var navWidth: CGFloat = 184 {
        didSet { UserDefaults.standard.set(Double(navWidth), forKey: "quad.navW") }
    }
    public var queueWidth: CGFloat = 184 {
        didSet { UserDefaults.standard.set(Double(queueWidth), forKey: "quad.queueW") }
    }
    public var pageSplit: CGFloat = 0.42 {
        didSet { UserDefaults.standard.set(Double(pageSplit), forKey: "quad.pageSplit") }
    }

    // MARK: - Accounts & Library
    public var statuses: [ProviderStatus] = []
    public var libraryCollections: [LibraryCollection] = []
    public var activeLibraryCollection: LibraryCollection? = nil
    public var foldedLibraryGroups: Set<CollectionGroup> = [] {
        didSet { UserDefaults.standard.set(foldedLibraryGroups.map(\.rawValue), forKey: "quad.libraryFolded") }
    }
    public var customPlaylists: [CustomPlaylist] = []
    public var likedKeys: Set<String> = []
    public var downloadedKeys: Set<String> = []
    public var dislikedTracks: [DislikedTrack] = []
    public var homeWallTracks: [Track] = []
    public var librarySource: MusicProviderID? = nil
    public var isLoadingLibrary: Bool = false

    // MARK: - Exact Quad Playback Queue (queue + upNext + detour + movedKeys)
    public var queue: [Track] = []
    public var currentIndex: Int = -1
    public var upNext: [Track] = []
    public var detour: Track? = nil
    public var movedKeys: Set<String> = []

    public var currentLyrics: LyricsData?
    public var isLoadingLyrics: Bool = false
    public var downloadingKeys: Set<String> = []
    public var isMixing: Bool = false
    public var playbackNote: String? = nil

    // MARK: - Wave State
    public var isWaveActive: Bool = false
    public var isMixActive: Bool = false
    public var waveMode: WaveMode = .mix {
        didSet { UserDefaults.standard.set(waveMode.rawValue, forKey: "quad.waveMode") }
    }
    public var waveSource: MusicProviderID? = nil
    public var waveFilters: WaveFilters = WaveFilters()
    public var waveSeed: Track? = nil
    public var waveGenres: [String] = []
    public var isLoadingWave: Bool = false

    // MARK: - Search (with live 300ms debounce)
    public var searchQuery: String = "" {
        didSet { scheduleLiveSearch() }
    }
    public var searchSource: MusicProviderID? = nil
    public var searchResults: SearchResults = .empty
    public var recentSearches: [String] = []
    public var isSearching: Bool = false

    // MARK: - Appearance (exact Quad defaults from appearance.js)
    public var accent: QuadAccent = .white {
        didSet { UserDefaults.standard.set(accent.rawValue, forKey: "quad.accent") }
    }
    public var accentFromCover: Bool = false {
        didSet { UserDefaults.standard.set(accentFromCover, forKey: "quad.fromCover") }
    }
    public var coverAccentColor: Color? = nil
    public var background: QuadBackground = .black {
        didSet { UserDefaults.standard.set(background.rawValue, forKey: "quad.background") }
    }
    public var density: QuadDensity = .normal {
        didSet { UserDefaults.standard.set(density.rawValue, forKey: "quad.density") }
    }
    public var roundness: Double = 1.0 {
        didSet { UserDefaults.standard.set(roundness, forKey: "quad.round") }
    }
    public var glowIntensity: Double = 0.25 {
        didSet { UserDefaults.standard.set(glowIntensity, forKey: "quad.glow") }
    }
    public var waveFX: QuadWaveFX = .full {
        didSet {
            UserDefaults.standard.set(waveFX.rawValue, forKey: "quad.waveFx")
            if waveFX != .off { lastWaveFX = waveFX }
        }
    }
    public var lastWaveFX: QuadWaveFX = .full

    // MARK: - Equalizer State
    public var eqEnabled: Bool = false {
        didSet { saveEQ() }
    }
    public var eqGains: [Double] = [0, 0, 0, 0, 0, 0, 0, 0] {
        didSet { saveEQ() }
    }

    public var activeAccentColor: Color {
        if accentFromCover, let coverAccentColor { return coverAccentColor }
        return accent.color
    }

    public var onAccentColor: Color { .black }

    public var currentTrack: Track? {
        if let detour { return detour }
        guard queue.indices.contains(currentIndex) else { return nil }
        return queue[currentIndex]
    }

    public var upcomingTracks: [(index: Int, track: Track)] {
        guard currentIndex + 1 < queue.count else { return [] }
        var result: [(Int, Track)] = []
        for idx in (currentIndex + 1)..<queue.count where result.count < 80 {
            let t = queue[idx]
            if !movedKeys.contains(t.key) {
                result.append((idx, t))
            }
        }
        return result
    }

    public var hasNextTrack: Bool {
        !upNext.isEmpty || upcomingIndex() < queue.count
    }

    public var connectedCount: Int {
        statuses.filter(\.connected).count
    }

    public var primaryAccount: ProviderStatus? {
        statuses.first(where: \.connected)
    }

    private var playRequestId = 0
    private var preparedStream: (key: String, stream: StreamInfo, at: Date)? = nil
    private var prepareTask: Task<Void, Never>?
    private var brokenInRow = 0
    private var waveFetchingMore = false
    private var mixFetchingMore = false
    private var switchingWave = false
    private var searchDebounceTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    private var coverColorTask: Task<Void, Never>?

    public init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("QuadSwift", isDirectory: true)
        let savedFolder = UserDefaults.standard.string(forKey: "quad.downloadFolder")
        let musicDir = savedFolder.map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? FileManager.default.urls(for: .musicDirectory, in: .userDomainMask).first!
                .appendingPathComponent("Quad", isDirectory: true)

        self.tokenStore = KeychainTokenStore()
        self.yandex = YandexMusicProvider(tokens: tokenStore)
        self.soundcloud = SoundCloudProvider(tokens: tokenStore)
        self.lyricsService = LyricsService()
        self.waveService = WaveService(storageDirectory: appSupport)
        self.playlistsStore = PlaylistsStore(storageDirectory: appSupport)
        self.downloadsStore = DownloadsStore(storageDirectory: appSupport, musicDirectory: musicDir)
        self.player = AudioPlayerEngine()

        // Restore persisted preferences
        if let v = UserDefaults.standard.string(forKey: "quad.accent"), let a = QuadAccent(rawValue: v) { accent = a }
        accentFromCover = UserDefaults.standard.bool(forKey: "quad.fromCover")
        if let v = UserDefaults.standard.string(forKey: "quad.background"), let b = QuadBackground(rawValue: v) { background = b }
        if let v = UserDefaults.standard.string(forKey: "quad.density"), let d = QuadDensity(rawValue: v) { density = d }
        if let v = UserDefaults.standard.object(forKey: "quad.round") as? Double { roundness = v }
        if let v = UserDefaults.standard.object(forKey: "quad.glow") as? Double { glowIntensity = v }
        if let v = UserDefaults.standard.string(forKey: "quad.waveFx"), let fx = QuadWaveFX(rawValue: v) {
            waveFX = fx
            if fx != .off { lastWaveFX = fx }
        }
        if let v = UserDefaults.standard.string(forKey: "quad.waveMode"), let m = WaveMode(rawValue: v) { waveMode = m }
        if let nw = UserDefaults.standard.object(forKey: "quad.navW") as? Double, nw >= 76, nw <= 300 { navWidth = CGFloat(nw) }
        if let qw = UserDefaults.standard.object(forKey: "quad.queueW") as? Double, qw >= 76, qw <= 360 { queueWidth = CGFloat(qw) }
        if let sp = UserDefaults.standard.object(forKey: "quad.pageSplit") as? Double, sp >= 0.25, sp <= 0.72 { pageSplit = CGFloat(sp) }
        if let rec = UserDefaults.standard.stringArray(forKey: "quad.recentSearches") { recentSearches = rec }
        if let folded = UserDefaults.standard.stringArray(forKey: "quad.libraryFolded") {
            foldedLibraryGroups = Set(folded.compactMap(CollectionGroup.init(rawValue:)))
        }
        eqEnabled = UserDefaults.standard.bool(forKey: "quad.eqEnabled")
        if let gains = UserDefaults.standard.array(forKey: "quad.eqGains") as? [Double], gains.count == 8 {
            eqGains = gains
        }

        player.onTrackEnded = { [weak self] in self?.handleTrackEnded() }
        player.onNextCommand = { [weak self] in self?.nextTrack() }
        player.onPreviousCommand = { [weak self] in self?.previousTrack() }
        player.onToggleCommand = { [weak self] in self?.player.togglePlayPause() }
        player.onPlaybackError = { [weak self] message in
            guard let self else { return }
            self.playbackNote = "не удалось включить"
            self.showToast("Ошибка воспроизведения: \(message)")
            self.skipBrokenIfNeeded(requestId: self.playRequestId)
        }
    }

    private func saveEQ() {
        UserDefaults.standard.set(eqEnabled, forKey: "quad.eqEnabled")
        UserDefaults.standard.set(eqGains, forKey: "quad.eqGains")
    }

    // MARK: - Navigation (exact entity.js history)

    public func navigate(to view: QuadViewID) {
        entityHistory.removeAll()
        withAnimation(.easeOut(duration: 0.22)) {
            showTrackPage = false
            playlistMenuTrack = nil
            currentView = view
        }
    }

    public func openEntity(_ target: QuadEntityTarget) {
        if case .entity = currentView {} else {
            entityHistory.removeAll()
            entityReturnView = currentView
        }
        entityHistory.append(target)
        withAnimation(.easeOut(duration: 0.22)) {
            showTrackPage = false
            playlistMenuTrack = nil
            currentView = .entity(target)
        }
    }

    public func entityBack() {
        _ = entityHistory.popLast()
        if let prev = entityHistory.last {
            withAnimation(.easeOut(duration: 0.2)) { currentView = .entity(prev) }
        } else {
            withAnimation(.easeOut(duration: 0.2)) { currentView = entityReturnView }
        }
    }

    // MARK: - Helpers & Toast

    public func provider(for id: MusicProviderID) -> (any MusicProvider)? {
        switch id {
        case .yandex: yandex
        case .soundcloud: soundcloud
        default: nil
        }
    }

    public func connectedProviders() async -> [any MusicProvider] {
        var list: [any MusicProvider] = []
        if await yandex.isConnected() { list.append(yandex) }
        if await soundcloud.isConnected() { list.append(soundcloud) }
        return list
    }

    public func showToast(_ text: String, actionLabel: String? = nil, action: (@MainActor () -> Void)? = nil) {
        toastTask?.cancel()
        withAnimation(.easeOut(duration: 0.22)) {
            toast = QuadToast(text: text, actionLabel: actionLabel, action: action)
        }
        let durationNs: UInt64 = action != nil ? 6_000_000_000 : 2_000_000_000
        toastTask = Task {
            try? await Task.sleep(nanoseconds: durationNs)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.22)) { toast = nil }
        }
    }

    // MARK: - Bootstrap & Refresh

    public func bootstrap() async {
        await refreshStatuses()
        await refreshLibraryAndHome()
    }

    public func refreshStatuses() async {
        async let yStatus = yandex.status()
        async let scStatus = soundcloud.status()
        statuses = await [yStatus, scStatus]
    }

    public func refreshLibraryAndHome() async {
        isLoadingLibrary = true
        defer { isLoadingLibrary = false }

        let connected = await connectedProviders()
        var remoteCols: [LibraryCollection] = []
        var likes: Set<String> = []
        var wall: [Track] = []

        for prov in connected {
            if let cols = try? await prov.library() {
                remoteCols.append(contentsOf: cols)
            }
            if let ids = try? await prov.likedIds() {
                for id in ids { likes.insert("\(prov.id.rawValue):\(id)") }
            }
            if let rnd = try? await prov.randomTracks(count: 80, skip: []) {
                wall.append(contentsOf: rnd.filter { $0.coverMedium != nil })
            }
        }

        let downloadsCol = await downloadsStore.libraryCollection()
        let downloaded = await downloadsStore.tracks()
        let playlists = await playlistsStore.load()
        let playlistCols = await playlistsStore.library()
        let dislikes = await waveService.loadDislikes()

        let likedCols = remoteCols.filter { $0.group == .liked }
        let otherRemoteCols = remoteCols.filter { $0.group != .liked }

        libraryCollections = likedCols + [downloadsCol] + otherRemoteCols + playlistCols
        if activeLibraryCollection == nil || !libraryCollections.contains(where: { $0.uniqueKey == activeLibraryCollection?.uniqueKey }) {
            activeLibraryCollection = libraryCollections.first
        }
        customPlaylists = playlists
        likedKeys = likes
        downloadedKeys = Set(downloaded.map(\.key))
        dislikedTracks = dislikes
        homeWallTracks = wall.shuffled()

        if !connected.isEmpty {
            waveGenres = await waveService.topGenres(connected: connected, source: waveSource)
        }
    }

    // MARK: - Auth

    public func connectYandex(token: String) async {
        do {
            try await yandex.saveToken(token)
            await waveService.forgetTaste()
            await refreshStatuses()
            await refreshLibraryAndHome()
            showToast("Яндекс Музыка подключена")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func connectSoundCloud(credentials: SoundCloudCredentials) async {
        do {
            try await soundcloud.saveCredentials(credentials)
            await waveService.forgetTaste()
            await refreshStatuses()
            await refreshLibraryAndHome()
            showToast("SoundCloud подключён")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func disconnect(providerId: MusicProviderID) async {
        if let prov = provider(for: providerId) {
            await prov.logout()
            await waveService.forgetTaste()
            await refreshStatuses()
            await refreshLibraryAndHome()
            showToast("\(providerId.displayName) отключён")
        }
    }

    // MARK: - Queue & Playback (exact port of music.js)

    public func play(tracks: [Track], startingAt index: Int = 0, asWave: Bool = false, asMix: Bool = false) {
        guard !tracks.isEmpty, tracks.indices.contains(index) else { return }
        reportListen(finished: false)
        queue = tracks
        currentIndex = index
        detour = nil
        movedKeys.removeAll()
        isWaveActive = asWave
        isMixActive = asMix
        if !asWave { waveSeed = nil }
        startTrack(tracks[index])
    }

    public func playUpNext(at position: Int) {
        guard upNext.indices.contains(position) else { return }
        reportListen(finished: false)
        let track = upNext.remove(at: position)
        detour = track
        startTrack(track)
    }

    public func playNext(track: Track) {
        guard currentTrack != nil else {
            play(tracks: [track])
            return
        }
        if upNext.contains(where: { $0.key == track.key }) {
            showToast("Этот трек уже стоит следующим")
            return
        }
        if currentIndex + 1 < queue.count,
           queue[(currentIndex + 1)...].contains(where: { $0.key == track.key }) {
            movedKeys.insert(track.key)
        }
        upNext.append(track)
        schedulePrepareNext()
        showToast("Следующим: \(track.title)")
    }

    public func removeUpNext(at position: Int) {
        guard upNext.indices.contains(position) else { return }
        let removed = upNext.remove(at: position)
        movedKeys.remove(removed.key)
    }

    public func jumpToQueue(index: Int) {
        guard queue.indices.contains(index) else { return }
        reportListen(finished: false)
        detour = nil
        currentIndex = index
        startTrack(queue[index])
    }

    private func upcomingIndex() -> Int {
        var idx = currentIndex + 1
        while idx < queue.count && movedKeys.contains(queue[idx].key) { idx += 1 }
        return idx
    }

    private func nextUpcomingTrack() -> Track? {
        if let first = upNext.first { return first }
        let idx = upcomingIndex()
        return queue.indices.contains(idx) ? queue[idx] : nil
    }

    public func nextTrack() {
        guard currentTrack != nil else { return }
        reportListen(finished: false)
        if !upNext.isEmpty {
            let next = upNext.removeFirst()
            detour = next
            startTrack(next)
            return
        }
        let idx = upcomingIndex()
        if idx < queue.count {
            detour = nil
            currentIndex = idx
            startTrack(queue[idx])
            maybeRefillActiveQueue()
        } else if isWaveActive {
            Task { await extendWave(autoPlayNext: true) }
        }
    }

    public func previousTrack() {
        guard currentTrack != nil else { return }
        if player.currentTime > 3.0 {
            player.seek(to: 0)
            return
        }
        if detour != nil, queue.indices.contains(currentIndex) {
            detour = nil
            startTrack(queue[currentIndex])
            return
        }
        if currentIndex > 0 {
            reportListen(finished: false)
            currentIndex -= 1
            startTrack(queue[currentIndex])
        } else {
            player.seek(to: 0)
        }
    }

    private func handleTrackEnded() {
        reportListen(finished: true)
        if !upNext.isEmpty {
            let next = upNext.removeFirst()
            detour = next
            startTrack(next)
            return
        }
        let idx = upcomingIndex()
        if idx < queue.count {
            detour = nil
            currentIndex = idx
            startTrack(queue[idx])
            maybeRefillActiveQueue()
        } else if isWaveActive {
            Task { await extendWave(autoPlayNext: true) }
        }
    }

    private func reportListen(finished: Bool) {
        guard !switchingWave, let track = currentTrack else { return }
        let dur = max(player.duration, track.durationSeconds, 1)
        let played = player.currentTime
        let heard = played / dur
        if finished || heard >= 0.8 {
            Task { await waveService.recordEvent(track: track, type: .finish, heard: heard) }
        } else if played > 0.5 && played < 30.0 && heard < 0.4 {
            Task { await waveService.recordEvent(track: track, type: .skip, heard: heard) }
            if isWaveActive { dropArtistFromQueue(track) }
        }
    }

    private func dropArtistFromQueue(_ track: Track) {
        guard let mainArtist = WaveAlgorithm.artistKeys(for: track).first else { return }
        var i = queue.count - 1
        while i > currentIndex {
            if WaveAlgorithm.artistKeys(for: queue[i]).first == mainArtist {
                queue.remove(at: i)
            }
            i -= 1
        }
    }

    private func skipBrokenIfNeeded(requestId: Int) {
        brokenInRow += 1
        guard brokenInRow < 5 else { brokenInRow = 0; return }
        Task {
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            guard playRequestId == requestId else { return }
            nextTrack()
        }
    }

    private func startTrack(_ track: Track) {
        playRequestId += 1
        let reqId = playRequestId
        playbackNote = nil
        currentLyrics = nil
        isLoadingLyrics = true
        updateCoverAccent(for: track)

        Task {
            do {
                let stream: StreamInfo
                if let ready = takePrepared(for: track) {
                    stream = ready
                } else {
                    stream = try await resolveStream(for: track)
                }
                guard playRequestId == reqId else { return }
                brokenInRow = 0
                if stream.preview { playbackNote = "отрывок" }
                player.loadAndPlay(track: track, stream: stream)
                schedulePrepareNext()
            } catch {
                guard playRequestId == reqId else { return }
                playbackNote = "не удалось включить"
                showToast("Не удалось включить: \(error.localizedDescription)")
                skipBrokenIfNeeded(requestId: reqId)
            }
        }

        Task {
            let loaded = await fetchLyrics(for: track)
            if currentTrack?.key == track.key {
                currentLyrics = loaded
                isLoadingLyrics = false
            }
        }
    }

    private func resolveStream(for track: Track) async throws -> StreamInfo {
        if let local = await downloadsStore.localStream(for: track) {
            return local
        }
        guard let prov = provider(for: track.provider) else {
            throw QuadError.noPlayableStream("Источник трека недоступен")
        }
        return try await prov.streamUrl(trackId: track.id)
    }

    private func takePrepared(for track: Track) -> StreamInfo? {
        guard let p = preparedStream else { return nil }
        preparedStream = nil
        if p.key == track.key && Date().timeIntervalSince(p.at) < 240 {
            return p.stream
        }
        return nil
    }

    private func schedulePrepareNext() {
        prepareTask?.cancel()
        let reqId = playRequestId
        prepareTask = Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled, playRequestId == reqId, let next = nextUpcomingTrack() else { return }
            if preparedStream?.key == next.key, Date().timeIntervalSince(preparedStream!.at) < 240 { return }
            if let stream = try? await resolveStream(for: next), playRequestId == reqId {
                preparedStream = (next.key, stream, Date())
            }
        }
    }

    private func updateCoverAccent(for track: Track) {
        coverColorTask?.cancel()
        guard let url = track.cover else { coverAccentColor = nil; return }
        coverColorTask = Task {
            guard let (data, _) = try? await URLSession.shared.data(from: url), !Task.isCancelled else { return }
            let extracted = await Task.detached(priority: .utility) {
                CoverColorExtractor.extractAccent(from: data)
            }.value
            if currentTrack?.key == track.key {
                withAnimation(.easeInOut(duration: 0.6)) {
                    coverAccentColor = extracted
                }
            }
        }
    }

    private func fetchLyrics(for track: Track) async -> LyricsData? {
        if let kind = track.lyrics, let prov = provider(for: track.provider) {
            if let direct = try? await prov.lyrics(trackId: track.id, kind: kind), !direct.lines.isEmpty {
                return direct
            }
        }
        return try? await lyricsService.find(track: track)
    }

    // MARK: - Infinite Mix (exact port of mix.js)

    public func playRandomMix() async {
        guard !isMixing else { return }
        let connected = await connectedProviders()
        guard !connected.isEmpty else { navigate(to: .accounts); return }
        isMixing = true
        defer { isMixing = false }

        let disliked = await waveService.dislikedKeys()
        var picked: [Track] = []
        for prov in connected {
            if let batch = try? await prov.randomTracks(count: 60, skip: disliked) {
                picked.append(contentsOf: batch)
            }
        }
        picked.shuffle()
        guard !picked.isEmpty else {
            showToast("Нет лайкнутых треков для микса")
            return
        }
        play(tracks: picked, startingAt: 0, asWave: false, asMix: true)
    }

    private func maybeRefillActiveQueue() {
        if isWaveActive && queue.count - currentIndex <= 4 && !waveFetchingMore {
            Task { await extendWave(autoPlayNext: false) }
        } else if isMixActive && queue.count - currentIndex <= 10 && !mixFetchingMore {
            Task { await extendMix() }
        }
    }

    private func extendMix() async {
        guard !mixFetchingMore else { return }
        mixFetchingMore = true
        defer { mixFetchingMore = false }
        let connected = await connectedProviders()
        let skip = Set(queue.map(\.key)).union(await waveService.dislikedKeys())
        var more: [Track] = []
        for prov in connected {
            if let batch = try? await prov.randomTracks(count: 60, skip: skip) {
                more.append(contentsOf: batch)
            }
        }
        more.shuffle()
        if isMixActive && !more.isEmpty { queue.append(contentsOf: more) }
    }

    // MARK: - Wave (exact port of wave.js)

    public func startWave() async {
        let connected = await connectedProviders()
        guard !connected.isEmpty else {
            navigate(to: .accounts)
            showToast("Подключи хотя бы один аккаунт")
            return
        }
        waveSeed = nil
        isLoadingWave = true
        defer { isLoadingWave = false }
        do {
            let batch = try await waveService.next(
                connected: connected,
                source: waveSource,
                mode: waveMode,
                count: 12,
                exclude: [],
                previousArtist: nil,
                filters: waveFilters,
                seed: nil
            )
            guard !batch.isEmpty else {
                showToast("Под такие настройки ничего не нашлось")
                return
            }
            play(tracks: batch, startingAt: 0, asWave: true)
        } catch {
            showToast("Не удалось собрать волну")
        }
    }

    /// Волна от конкретного трека: если он уже играет, музыка не прерывается!
    public func startWave(from seed: Track) async {
        let connected = await connectedProviders()
        guard !connected.isEmpty else { return }
        let alreadyPlaying = currentTrack?.key == seed.key
        waveSeed = seed
        isLoadingWave = true
        defer { isLoadingWave = false }
        do {
            let similar = try await waveService.next(
                connected: connected,
                source: waveSource,
                mode: waveMode,
                count: 12,
                exclude: [seed.key],
                previousArtist: WaveAlgorithm.artistKeys(for: seed).first,
                filters: nil,
                seed: seed
            )
            let newQueue = [seed] + similar
            if alreadyPlaying {
                queue = newQueue
                currentIndex = 0
                detour = nil
                movedKeys.removeAll()
                isWaveActive = true
                isMixActive = false
            } else {
                play(tracks: newQueue, startingAt: 0, asWave: true)
                waveSeed = seed
            }
            showToast("Волна по треку: \(seed.title)")
        } catch {
            showToast("Не удалось собрать волну")
        }
    }

    /// Смена режима/фильтра прямо во время волны — без записи пропуска!
    public func applyWaveChanges() async {
        guard isWaveActive else { return }
        let connected = await connectedProviders()
        guard !connected.isEmpty else { return }
        isLoadingWave = true
        defer { isLoadingWave = false }

        let playedSlice = currentIndex >= 0 ? Array(queue.prefix(currentIndex + 1)) : []
        let exclude = Set(playedSlice.map(\.key))
        let prevArtist = currentTrack.flatMap { WaveAlgorithm.artistKeys(for: $0).first }
        do {
            let batch = try await waveService.next(
                connected: connected,
                source: waveSource,
                mode: waveMode,
                count: 12,
                exclude: exclude,
                previousArtist: prevArtist,
                filters: waveFilters,
                seed: waveSeed
            )
            guard !batch.isEmpty else {
                showToast("Под такие настройки ничего не нашлось")
                return
            }
            let nextPos = max(0, currentIndex + 1)
            if nextPos <= queue.count {
                queue.replaceSubrange(nextPos..<queue.count, with: batch)
            } else {
                queue.append(contentsOf: batch)
            }
            switchingWave = true
            detour = nil
            currentIndex = nextPos
            startTrack(queue[nextPos])
            switchingWave = false
        } catch {}
    }

    private func extendWave(autoPlayNext: Bool) async {
        guard !waveFetchingMore else { return }
        waveFetchingMore = true
        defer { waveFetchingMore = false }
        let connected = await connectedProviders()
        guard !connected.isEmpty else { return }
        let exclude = Set(queue.suffix(60).map(\.key))
        let prevArtist = queue.last.flatMap { WaveAlgorithm.artistKeys(for: $0).first }
        if let more = try? await waveService.next(
            connected: connected,
            source: waveSource,
            mode: waveMode,
            count: 10,
            exclude: exclude,
            previousArtist: prevArtist,
            filters: waveFilters,
            seed: waveSeed
        ), !more.isEmpty {
            queue.append(contentsOf: more)
            if autoPlayNext, currentIndex + 1 < queue.count {
                currentIndex += 1
                startTrack(queue[currentIndex])
            }
        }
    }

    // MARK: - Likes, Dislikes, Downloads, Playlists

    public func isLiked(_ track: Track) -> Bool {
        likedKeys.contains(track.key)
    }

    public func toggleLike(_ track: Track) async {
        guard let prov = provider(for: track.provider) else { return }
        let willLike = !isLiked(track)
        if willLike { likedKeys.insert(track.key) } else { likedKeys.remove(track.key) }
        do {
            try await prov.setLiked(trackId: track.id, liked: willLike)
            await waveService.forgetTaste()
            if willLike {
                await waveService.recordEvent(track: track, type: .like, heard: nil)
                // Лайк в волне сразу подкладывает 3 похожих трека!
                if isWaveActive {
                    let connected = await connectedProviders()
                    let similar = await waveService.similar(
                        connected: connected,
                        track: track,
                        count: 3,
                        exclude: Set(queue.map(\.key))
                    )
                    if isWaveActive && !similar.isEmpty {
                        let insertAt = min(currentIndex + 1, queue.count)
                        queue.insert(contentsOf: similar, at: insertAt)
                    }
                }
            }
        } catch {
            if willLike { likedKeys.remove(track.key) } else { likedKeys.insert(track.key) }
            showToast("Не удалось обновить лайк")
        }
    }

    public func dislikeTrack(_ track: Track) async {
        await waveService.dislike(track: track)
        dislikedTracks = await waveService.loadDislikes()
        if isWaveActive { dropArtistFromQueue(track) }
        if currentTrack?.key == track.key {
            switchingWave = true
            nextTrack()
            switchingWave = false
            if currentTrack?.key == track.key { player.pause() }
        }
        showToast("Больше не поставлю: \(track.title)", actionLabel: "Отменить") { [weak self] in
            Task {
                await self?.undislike(key: track.key)
                self?.showToast("Вернул обратно")
            }
        }
    }

    public func undislike(key: String) async {
        await waveService.undislike(key: key)
        dislikedTracks = await waveService.loadDislikes()
    }

    public func shareCurrentTrack() {
        guard let track = currentTrack else { return }
        let link: String
        if let p = track.page { link = p.absoluteString }
        else if track.provider == .yandex { link = "https://music.yandex.ru/track/\(track.id)" }
        else { link = "\(track.artists) — \(track.title)" }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(link, forType: .string)
        showToast("Ссылка скопирована: \(track.title)")
    }

    public func downloadTrack(_ track: Track) async {
        guard track.canDownload, !downloadingKeys.contains(track.key) else { return }
        downloadingKeys.insert(track.key)
        defer { downloadingKeys.remove(track.key) }
        do {
            guard let prov = provider(for: track.provider) else { return }
            let stream = try await prov.streamUrl(trackId: track.id)
            _ = try await downloadsStore.save(track: track, stream: stream)
            downloadedKeys.insert(track.key)
            showToast("Сохранено: \(track.title)")
            await refreshLibraryAndHome()
        } catch {
            showToast("Ошибка сохранения: \(error.localizedDescription)")
        }
    }

    public func createPlaylist(title: String) async -> CustomPlaylist? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let pl = await playlistsStore.create(title: trimmed)
        customPlaylists = await playlistsStore.load()
        await refreshLibraryAndHome()
        return pl
    }

    public func deletePlaylist(id: String) async {
        await playlistsStore.remove(id: id)
        customPlaylists = await playlistsStore.load()
        await refreshLibraryAndHome()
    }

    public func toggleTrackInPlaylist(playlistId: String, track: Track) async {
        customPlaylists = await playlistsStore.toggleTrack(playlistId: playlistId, track: track)
        await refreshLibraryAndHome()
    }

    // MARK: - Search (300ms live debounce like search.js)

    private func scheduleLiveSearch() {
        searchDebounceTask?.cancel()
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            searchResults = .empty
            isSearching = false
            return
        }
        guard connectedCount > 0 else { return }
        searchDebounceTask = Task {
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            await performSearch()
        }
    }

    public func rememberSearch(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var recent = recentSearches.filter { $0.lowercased() != trimmed.lowercased() }
        recent.insert(trimmed, at: 0)
        recentSearches = Array(recent.prefix(8))
        UserDefaults.standard.set(recentSearches, forKey: "quad.recentSearches")
    }

    public func performSearch() async {
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            searchResults = .empty
            return
        }
        isSearching = true
        defer { isSearching = false }

        let connected = await connectedProviders()
        let targets = searchSource.flatMap { src in connected.filter { $0.id == src } } ?? connected
        var best: SearchBest?
        var tracks: [Track] = []
        var artists: [ArtistItem] = []
        var albums: [AlbumItem] = []

        for prov in targets {
            if let res = try? await prov.search(text: trimmed) {
                if best == nil { best = res.best }
                tracks.append(contentsOf: res.tracks)
                artists.append(contentsOf: res.artists)
                albums.append(contentsOf: res.albums)
            }
        }
        searchResults = SearchResults(best: best, tracks: tracks, artists: artists, albums: albums)
    }

    public func loadCollectionPage(_ col: LibraryCollection, offset: Int) async throws -> CollectionPage {
        switch col.provider {
        case .downloads:
            return CollectionPage(tracks: await downloadsStore.tracks(), nextOffset: nil)
        case .quad:
            return CollectionPage(tracks: await playlistsStore.collection(id: col.collectionId), nextOffset: nil)
        default:
            guard let prov = provider(for: col.provider) else {
                return CollectionPage(tracks: [], nextOffset: nil)
            }
            return try await prov.collection(collectionId: col.collectionId, offset: offset)
        }
    }

    public func loadArtistDetail(_ item: ArtistItem) async throws -> ArtistDetail {
        guard let prov = provider(for: item.provider) else {
            throw QuadError.notConnected(item.provider)
        }
        return try await prov.artist(artistId: item.id)
    }

    public static func plural(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
        let m100 = abs(n) % 100
        let m10 = m100 % 10
        if m100 >= 11 && m100 <= 19 { return many }
        if m10 == 1 { return one }
        if m10 >= 2 && m10 <= 4 { return few }
        return many
    }
}

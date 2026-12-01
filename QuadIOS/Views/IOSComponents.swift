import QuadCore
import SwiftUI
import UIKit

public func formatDuration(_ seconds: TimeInterval) -> String {
    guard seconds.isFinite && seconds >= 0 else { return "0:00" }
    let total = Int(seconds)
    return String(format: "%d:%02d", total / 60, total % 60)
}

public enum QuadPalette {
    static let text = Color(red: 235 / 255, green: 235 / 255, blue: 238 / 255)
    static let muted = Color(red: 142 / 255, green: 142 / 255, blue: 147 / 255)
    static let hover = Color.white.opacity(0.07)
}

// MARK: - Кэш обложек с дедупликацией и ретраями (обложки больше не пропадают!)

final class QuadImageCache: @unchecked Sendable {
    static let shared = QuadImageCache()

    private let memory = NSCache<NSURL, UIImage>()
    private let loader: ImageLoaderActor

    private init() {
        memory.countLimit = 450
        memory.totalCostLimit = 140 * 1024 * 1024

        let config = URLSessionConfiguration.default
        config.urlCache = URLCache(
            memoryCapacity: 40 * 1024 * 1024,
            diskCapacity: 180 * 1024 * 1024,
            diskPath: "quad-image-cache"
        )
        config.requestCachePolicy = .returnCacheDataElseLoad
        config.httpMaximumConnectionsPerHost = 8
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 30
        self.loader = ImageLoaderActor(session: URLSession(configuration: config))
    }

    func cachedImage(for url: URL) -> UIImage? {
        memory.object(forKey: url as NSURL)
    }

    func load(url: URL) async -> UIImage? {
        if let hit = cachedImage(for: url) {
            return hit
        }
        if let image = await loader.load(url: url) {
            let cost = Int(image.size.width * image.size.height * image.scale * image.scale * 4)
            memory.setObject(image, forKey: url as NSURL, cost: max(cost, 1))
            return image
        }
        return nil
    }
}

private actor ImageLoaderActor {
    private let session: URLSession
    private var inFlight: [URL: Task<UIImage?, Never>] = [:]

    init(session: URLSession) {
        self.session = session
    }

    func load(url: URL) async -> UIImage? {
        if let existing = inFlight[url] {
            return await existing.value
        }

        let task = Task<UIImage?, Never>(priority: .utility) { [session] in
            for attempt in 0..<3 {
                if Task.isCancelled { return nil }
                var req = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 15)
                req.setValue("image/webp,image/png,image/jpeg,*/*;q=0.8", forHTTPHeaderField: "Accept")
                do {
                    let (data, response) = try await session.data(for: req)
                    if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                        if attempt < 2 {
                            try? await Task.sleep(nanoseconds: UInt64(350_000_000 * (attempt + 1)))
                            continue
                        }
                        return nil
                    }
                    if let image = UIImage(data: data) {
                        return image
                    }
                } catch {
                    if attempt < 2 {
                        try? await Task.sleep(nanoseconds: UInt64(400_000_000 * (attempt + 1)))
                        continue
                    }
                }
            }
            return nil
        }

        inFlight[url] = task
        let result = await task.value
        inFlight.removeValue(forKey: url)
        return result
    }
}

// MARK: - Настоящие чистые iOS 26 Liquid Glass кнопки

struct QuadPrimaryPillButton<Label: View>: View {
    let accent: Color
    var height: CGFloat = 46
    var horizontalPadding: CGFloat = 24
    var disabled: Bool = false
    let action: () -> Void
    @ViewBuilder let label: () -> Label

    var body: some View {
        Button(action: action) {
            label()
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.black)
                .padding(.horizontal, horizontalPadding)
                .frame(height: height)
                .background(accent.opacity(0.95), in: Capsule())
                .glassEffect(.clear.interactive(), in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.42 : 1)
    }
}

struct QuadGlassPillButton<Label: View>: View {
    var active: Bool = false
    var accent: Color = .white
    var height: CGFloat = 44
    var horizontalPadding: CGFloat = 20
    var disabled: Bool = false
    let action: () -> Void
    @ViewBuilder let label: () -> Label

    var body: some View {
        Button(action: action) {
            label()
                .font(.system(size: height <= 34 ? 13 : 15, weight: active ? .semibold : .medium))
                .foregroundStyle(active ? accent : Color.white.opacity(0.92))
                .padding(.horizontal, horizontalPadding)
                .frame(height: height)
                .glassEffect(
                    active ? .regular.tint(accent.opacity(0.24)).interactive() : .regular.interactive(),
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.4 : 1)
    }
}

struct QuadGlassCircleButton<Label: View>: View {
    var size: CGFloat = 44
    var active: Bool = false
    var accent: Color = .white
    var disabled: Bool = false
    let action: () -> Void
    @ViewBuilder let label: () -> Label

    var body: some View {
        Button(action: action) {
            label()
                .foregroundStyle(disabled ? QuadPalette.muted : (active ? accent : .white))
                .frame(width: size, height: size)
                .glassEffect(
                    active ? .regular.tint(accent.opacity(0.24)).interactive() : .regular.interactive(),
                    in: Circle()
                )
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.42 : 1)
    }
}

// MARK: - Фоновое свечение и кэшированные обложки

struct IOSCoverAmbientGlow: View {
    let url: URL?
    let opacity: Double
    @State private var uiImage: UIImage?
    @State private var drift = false

    var body: some View {
        GeometryReader { geo in
            if let uiImage, opacity > 0.005 {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: geo.size.width * 1.25, height: geo.size.height * 1.25)
                    .blur(radius: 95)
                    .saturation(1.38)
                    .scaleEffect(drift ? 1.15 : 1.03)
                    .rotationEffect(.degrees(drift ? 12 : 0))
                    .opacity(opacity)
                    .animation(.easeInOut(duration: 20).repeatForever(autoreverses: true), value: drift)
                    .onAppear { drift = true }
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
            }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
        .task(id: url) {
            guard let url else {
                uiImage = nil
                return
            }
            if let hit = QuadImageCache.shared.cachedImage(for: url) {
                uiImage = hit
                return
            }
            if let loaded = await QuadImageCache.shared.load(url: url) {
                withAnimation(.easeInOut(duration: 0.5)) {
                    uiImage = loaded
                }
            }
        }
    }
}

struct TrackArtworkView: View {
    let url: URL?
    let size: CGFloat
    var cornerRadius: CGFloat = 8

    @State private var uiImage: UIImage?

    init(url: URL?, size: CGFloat, cornerRadius: CGFloat = 8) {
        self.url = url
        self.size = size
        self.cornerRadius = cornerRadius
        if let url, let cached = QuadImageCache.shared.cachedImage(for: url) {
            _uiImage = State(initialValue: cached)
        } else {
            _uiImage = State(initialValue: nil)
        }
    }

    var body: some View {
        Group {
            if let uiImage {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipped()
            } else {
                ZStack {
                    Color(white: 0.11)
                    Image(systemName: "music.note")
                        .font(.system(size: max(12, size * 0.26), weight: .light))
                        .foregroundStyle(Color.white.opacity(0.24))
                }
                .frame(width: size, height: size)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .task(id: url) {
            guard let url else {
                uiImage = nil
                return
            }
            if let hit = QuadImageCache.shared.cachedImage(for: url) {
                uiImage = hit
                return
            }
            if let loaded = await QuadImageCache.shared.load(url: url) {
                uiImage = loaded
            }
        }
    }
}

struct PlayingBarsView: View {
    let isPlaying: Bool
    let color: Color
    @State private var animate = false

    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(0..<3, id: \.self) { i in
                Capsule()
                    .fill(color)
                    .frame(width: 2, height: isPlaying ? (animate ? heightsA[i] : heightsB[i]) : 5)
                    .animation(
                        isPlaying
                            ? .easeInOut(duration: 0.55 + Double(i) * 0.14).repeatForever(autoreverses: true)
                            : .default,
                        value: animate
                    )
            }
        }
        .frame(height: 13, alignment: .bottom)
        .onAppear { animate = true }
    }

    private let heightsA: [CGFloat] = [13, 6, 10]
    private let heightsB: [CGFloat] = [4, 13, 5]
}

// MARK: - Строка трека для iPhone

struct IOSTrackRowView: View {
    let track: Track
    let isCurrent: Bool
    let isPlaying: Bool
    var onRemoveFromPlaylist: (() -> Void)? = nil
    let onPlay: () -> Void
    @Environment(IOSAppModel.self) private var model

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                TrackArtworkView(url: track.cover, size: 48, cornerRadius: CGFloat(8.0 * model.roundness))
                if isCurrent {
                    RoundedRectangle(cornerRadius: CGFloat(8.0 * model.roundness), style: .continuous)
                        .fill(Color.black.opacity(0.45))
                        .frame(width: 48, height: 48)
                    PlayingBarsView(isPlaying: isPlaying, color: model.activeAccentColor)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(track.title)
                        .font(.system(size: 15, weight: isCurrent ? .semibold : .regular))
                        .foregroundStyle(isCurrent ? model.activeAccentColor : QuadPalette.text)
                        .lineLimit(1)

                    if model.downloadedKeys.contains(track.key) {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(model.activeAccentColor.opacity(0.8))
                    }
                }

                HStack(spacing: 5) {
                    Text(track.artists)
                        .font(.system(size: 13))
                        .foregroundStyle(QuadPalette.muted)
                        .lineLimit(1)
                    if track.provider == .soundcloud {
                        Text("SC")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(QuadPalette.muted)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Menu {
                trackMenuItems
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15))
                    .foregroundStyle(QuadPalette.muted)
                    .frame(width: 34, height: 34)
                    .contentShape(Rectangle())
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isCurrent ? Color.white.opacity(0.06) : Color.clear)
        )
        .contentShape(Rectangle())
        .onTapGesture(perform: onPlay)
        .contextMenu { trackMenuItems }
    }

    @ViewBuilder
    private var trackMenuItems: some View {
        Button("Играть следующим", systemImage: "text.line.first.and.arrowtriangle.forward") {
            model.playNext(track: track)
        }
        Button("Волна по этому треку", systemImage: "waveform") {
            Task { await model.startWave(from: track) }
        }
        Button(model.isLiked(track) ? "Убрать лайк" : "Мне нравится",
               systemImage: model.isLiked(track) ? "heart.slash" : "heart") {
            Task { await model.toggleLike(track) }
        }
        Button("Добавить в плейлист", systemImage: "plus") {
            model.playlistSheetTrack = track
        }
        if track.canDownload && !model.downloadedKeys.contains(track.key) {
            Button("Скачать MP3", systemImage: "arrow.down.circle") {
                Task { await model.downloadTrack(track) }
            }
        }
        Divider()
        if let firstArtist = track.artistList.first {
            Button("Исполнитель: \(firstArtist.name)", systemImage: "person") {
                model.openEntity(.artist(ArtistItem(
                    provider: track.provider,
                    id: firstArtist.id,
                    collectionId: "artist:\(firstArtist.id)",
                    title: firstArtist.name,
                    subtitle: "Исполнитель",
                    cover: nil
                )))
            }
        }
        if let albumId = track.albumId, let albumTitle = track.album {
            Button("Альбом: \(albumTitle)", systemImage: "square.stack") {
                model.openEntity(.album(AlbumItem(
                    provider: track.provider,
                    id: albumId,
                    collectionId: "album:\(albumId)",
                    title: albumTitle,
                    subtitle: track.artists,
                    cover: track.coverMedium
                )))
            }
        }
        Button("Скопировать ссылку", systemImage: "link") {
            model.copyTrackLink(track)
        }
        Button("Не нравится", systemImage: "nosign", role: .destructive) {
            Task { await model.dislikeTrack(track) }
        }
        if let onRemoveFromPlaylist {
            Button("Убрать из плейлиста", systemImage: "trash", role: .destructive, action: onRemoveFromPlaylist)
        }
    }
}

struct IOSSourceSwitcherView: View {
    @Binding var selection: MusicProviderID?
    var allLabel: String = "Все"
    var onChange: (() -> Void)? = nil
    @Environment(IOSAppModel.self) private var model

    var body: some View {
        let connected = model.statuses.filter(\.connected)
        if connected.count > 1 {
            GlassEffectContainer(spacing: 6) {
                HStack(spacing: 6) {
                    QuadGlassPillButton(
                        active: selection == nil,
                        accent: model.activeAccentColor,
                        height: 32,
                        horizontalPadding: 14
                    ) {
                        withAnimation(.snappy) { selection = nil }
                        onChange?()
                    } label: {
                        Text(allLabel)
                    }

                    ForEach(connected) { st in
                        QuadGlassPillButton(
                            active: selection == st.id,
                            accent: model.activeAccentColor,
                            height: 32,
                            horizontalPadding: 14
                        ) {
                            withAnimation(.snappy) { selection = st.id }
                            onChange?()
                        } label: {
                            Text(st.id == .yandex ? "Яндекс" : "SoundCloud")
                        }
                    }
                }
            }
        }
    }
}

struct IOSPlaylistPickerSheet: View {
    let track: Track
    @Environment(IOSAppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var newName = ""

    var body: some View {
        NavigationStack {
            List {
                Section("Добавить в плейлист") {
                    if model.customPlaylists.isEmpty {
                        Text("Пока нет своих плейлистов Quad")
                            .foregroundStyle(QuadPalette.muted)
                    } else {
                        ForEach(model.customPlaylists) { pl in
                            let added = pl.tracks.contains { $0.key == track.key }
                            Button {
                                Task { await model.toggleTrackInPlaylist(playlistId: pl.id, track: track) }
                            } label: {
                                HStack {
                                    Text(pl.title)
                                        .foregroundStyle(added ? model.activeAccentColor : .white)
                                    Spacer()
                                    if added {
                                        Image(systemName: "checkmark")
                                            .foregroundStyle(model.activeAccentColor)
                                    }
                                }
                            }
                        }
                    }
                }

                Section("Создать новый") {
                    HStack {
                        TextField("Название плейлиста", text: $newName)
                        Button("Создать") {
                            let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            newName = ""
                            Task {
                                if let pl = await model.createPlaylist(title: trimmed) {
                                    await model.toggleTrackInPlaylist(playlistId: pl.id, track: track)
                                }
                            }
                        }
                        .disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.black)
            .navigationTitle(track.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .preferredColorScheme(.dark)
    }
}

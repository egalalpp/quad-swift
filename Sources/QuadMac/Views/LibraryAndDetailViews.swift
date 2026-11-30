import QuadCore
import SwiftUI

/// Медиатека 1 в 1 как в library.js + collections.css:
/// Двухколоночная страница: слева обложка/кнопки + аккордеон коллекций, справа сразу треки.
struct LibraryView: View {
    @Environment(AppModel.self) private var model

    @State private var tracks: [Track] = []
    @State private var nextOffset: Int? = 0
    @State private var isLoadingTracks = false
    @State private var errorText: String?

    private var visibleCollections: [LibraryCollection] {
        guard let src = model.librarySource else { return model.libraryCollections }
        return model.libraryCollections.filter {
            $0.provider == src || $0.provider == .quad || $0.provider == .downloads
        }
    }

    private var pinnedCollections: [LibraryCollection] {
        visibleCollections.filter { $0.group == .liked || $0.group == .downloads }
    }

    private var activeCol: LibraryCollection? {
        if let cur = model.activeLibraryCollection,
           visibleCollections.contains(where: { $0.uniqueKey == cur.uniqueKey }) {
            return cur
        }
        return visibleCollections.first
    }

    private let groups: [(group: CollectionGroup, title: String, empty: String)] = [
        (.playlists, "Плейлисты", "Свои плейлисты появятся здесь"),
        (.albums, "Альбомы", "Добавленные альбомы появятся здесь"),
        (.collections, "Сборники", "Добавленные сборники появятся здесь")
    ]

    var body: some View {
        if model.connectedCount == 0 && model.downloadedKeys.isEmpty && model.customPlaylists.isEmpty {
            VStack(spacing: 14) {
                Spacer()
                Text("Подключи аккаунт, чтобы увидеть медиатеку")
                    .font(.system(size: 16, weight: .light))
                    .foregroundStyle(QuadPalette.muted)
                QuadGlassPillButton(accent: model.activeAccentColor, height: 36, horizontalPadding: 18) {
                    model.navigate(to: .accounts)
                } label: {
                    Text("Аккаунты")
                }
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if model.isLoadingLibrary && model.libraryCollections.isEmpty {
            VStack {
                Spacer()
                Text("Загрузка").foregroundStyle(QuadPalette.muted)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            HStack(alignment: .top, spacing: 40) {
                // ЛЕВАЯ КОЛОНКА (.collection-hero — 252pt)
                VStack(alignment: .leading, spacing: 0) {
                    if let col = activeCol {
                        CollectionHeroHeader(
                            title: col.title,
                            subtitle: "\(max(col.count, tracks.count)) \(AppModel.plural(max(col.count, tracks.count), "трек", "трека", "треков"))",
                            cover: col.cover,
                            mosaicCovers: mosaicCovers,
                            isRound: false,
                            canPlay: !tracks.isEmpty,
                            onPlay: { model.play(tracks: tracks, startingAt: 0) },
                            onShuffle: { model.play(tracks: tracks.shuffled(), startingAt: 0) }
                        )
                    }

                    // Список коллекций с аккордеоном (.hero-extras)
                    ScrollView(showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(pinnedCollections, id: \.uniqueKey) { col in
                                collectionLinkRow(col)
                            }

                            ForEach(groups, id: \.group) { spec in
                                let items = visibleCollections.filter { $0.group == spec.group }
                                let folded = model.foldedLibraryGroups.contains(spec.group)

                                Button {
                                    withAnimation(.easeOut(duration: 0.2)) {
                                        if folded { model.foldedLibraryGroups.remove(spec.group) }
                                        else { model.foldedLibraryGroups.insert(spec.group) }
                                    }
                                } label: {
                                    HStack(spacing: 8) {
                                        Text(spec.title)
                                            .font(.system(size: 12))
                                            .foregroundStyle(QuadPalette.muted)
                                        Spacer()
                                        Text("\(items.count)")
                                            .font(.system(size: 12).monospacedDigit())
                                            .foregroundStyle(QuadPalette.muted)
                                        Image(systemName: "chevron.down")
                                            .font(.system(size: 10, weight: .medium))
                                            .foregroundStyle(QuadPalette.muted)
                                            .rotationEffect(.degrees(folded ? -90 : 0))
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 6)
                                    .padding(.top, 10)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                if !folded {
                                    if items.isEmpty {
                                        Text(spec.empty)
                                            .font(.system(size: 12))
                                            .foregroundStyle(QuadPalette.muted.opacity(0.7))
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 4)
                                    } else {
                                        ForEach(items, id: \.uniqueKey) { col in
                                            collectionLinkRow(col)
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.bottom, 26)
                    }
                    .padding(.top, 20)
                    .padding(.horizontal, -8)
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .black, location: 0.0),
                                .init(color: .black, location: 0.90),
                                .init(color: .clear, location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                }
                .frame(width: 248, alignment: .topLeading)
                .frame(maxHeight: .infinity)

                // ПРАВАЯ КОЛОНКА (.collection-main — список треков выбранной коллекции)
                ScrollView {
                    VStack(alignment: .leading, spacing: 2) {
                        if let errorText {
                            Text(errorText)
                                .font(.system(size: 13))
                                .foregroundStyle(.red)
                                .padding(.bottom, 10)
                        }

                        if tracks.isEmpty && !isLoadingTracks {
                            Text(activeCol?.provider == .downloads ? "Скачанных треков пока нет" : "Здесь пока пусто")
                                .font(.system(size: 14))
                                .foregroundStyle(QuadPalette.muted)
                                .frame(maxWidth: .infinity)
                                .padding(.top, 60)
                        } else {
                            LazyVStack(spacing: 1) {
                                ForEach(Array(tracks.enumerated()), id: \.element.key) { idx, track in
                                    TrackRowView(
                                        index: idx,
                                        track: track,
                                        isCurrent: model.currentTrack?.key == track.key,
                                        isPlaying: model.player.isPlaying,
                                        onRemoveFromPlaylist: activeCol?.provider == .quad ? {
                                            if let plId = activeCol?.collectionId {
                                                Task {
                                                    await model.toggleTrackInPlaylist(playlistId: plId, track: track)
                                                    tracks.removeAll { $0.key == track.key }
                                                }
                                            }
                                        } : nil
                                    ) {
                                        model.play(tracks: tracks, startingAt: idx)
                                    }
                                    .onAppear {
                                        if idx >= tracks.count - 12, nextOffset != nil, !isLoadingTracks {
                                            Task { await loadMore() }
                                        }
                                    }
                                }
                            }
                        }

                        if isLoadingTracks {
                            ProgressView()
                                .controlSize(.small)
                                .frame(maxWidth: .infinity)
                                .padding()
                        }
                    }
                    .padding(.bottom, 24)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(.horizontal, 28)
            .padding(.top, 14)
            .task(id: activeCol?.uniqueKey ?? "none") {
                await reloadActiveCollection()
            }
        }
    }

    private var mosaicCovers: [URL] {
        var seen: Set<URL> = []
        var result: [URL] = []
        for t in tracks {
            if let u = t.coverMedium ?? t.cover, seen.insert(u).inserted {
                result.append(u)
                if result.count == 4 { break }
            }
        }
        return result
    }

    private func collectionLinkRow(_ col: LibraryCollection) -> some View {
        let isActive = activeCol?.uniqueKey == col.uniqueKey
        return Button {
            model.activeLibraryCollection = col
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    if let cover = col.cover {
                        TrackArtworkView(url: cover, size: 34, cornerRadius: CGFloat(6.0 * model.roundness))
                    } else {
                        RoundedRectangle(cornerRadius: CGFloat(6.0 * model.roundness), style: .continuous)
                            .fill(QuadPalette.hover)
                            .frame(width: 34, height: 34)
                            .overlay(
                                Image(systemName: col.provider == .downloads ? "arrow.down" : "heart")
                                    .font(.system(size: 13, weight: .light))
                                    .foregroundStyle(isActive ? model.activeAccentColor : QuadPalette.muted)
                            )
                    }
                }
                .frame(width: 34, height: 34)

                Text(col.title)
                    .font(.system(size: 13))
                    .foregroundStyle(isActive ? .white : QuadPalette.muted)
                    .lineLimit(1)

                Spacer(minLength: 4)

                Text("\(col.count)")
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(QuadPalette.muted)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isActive ? Color.white.opacity(0.08) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func reloadActiveCollection() async {
        tracks = []
        nextOffset = 0
        errorText = nil
        await loadMore()
    }

    private func loadMore() async {
        guard let col = activeCol, let offset = nextOffset, !isLoadingTracks else { return }
        isLoadingTracks = true
        defer { isLoadingTracks = false }
        do {
            let page = try await model.loadCollectionPage(col, offset: offset)
            let existing = Set(tracks.map(\.key))
            tracks.append(contentsOf: page.tracks.filter { !existing.contains($0.key) })
            nextOffset = page.nextOffset
        } catch {
            errorText = error.localizedDescription
        }
    }
}

/// Левая шапка коллекции (.collection-hero): обложка в 4 рамках (или мозаика 2×2), заголовок, Слушать + Перемешать.
struct CollectionHeroHeader: View {
    let title: String
    let subtitle: String
    let cover: URL?
    let mosaicCovers: [URL]
    let isRound: Bool
    let canPlay: Bool
    let onPlay: () -> Void
    let onShuffle: () -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        let coverSide: CGFloat = 196
        let radius: CGFloat = isRound ? coverSide / 2 : CGFloat(12.0 * model.roundness)
        let glowUrl = cover ?? mosaicCovers.first

        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                if let glowUrl {
                    AsyncImage(url: glowUrl) { phase in
                        if case .success(let img) = phase {
                            img.resizable().scaledToFill()
                                .frame(width: 170, height: 170)
                                .clipped()
                                .blur(radius: 40)
                                .saturation(1.3)
                                .opacity(0.5)
                        }
                    }
                    .frame(width: coverSide, height: coverSide)
                    .allowsHitTesting(false)
                }

                QuadCoverFrame(size: coverSide) {
                    if let cover {
                        TrackArtworkView(url: cover, size: coverSide, cornerRadius: radius)
                    } else if mosaicCovers.count == 4 {
                        // Мозаика 2×2 из первых 4 обложек (showMosaic из track-list.js)
                        VStack(spacing: 0) {
                            HStack(spacing: 0) {
                                TrackArtworkView(url: mosaicCovers[0], size: coverSide / 2, cornerRadius: 0)
                                TrackArtworkView(url: mosaicCovers[1], size: coverSide / 2, cornerRadius: 0)
                            }
                            HStack(spacing: 0) {
                                TrackArtworkView(url: mosaicCovers[2], size: coverSide / 2, cornerRadius: 0)
                                TrackArtworkView(url: mosaicCovers[3], size: coverSide / 2, cornerRadius: 0)
                            }
                        }
                        .frame(width: coverSide, height: coverSide)
                        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                    } else {
                        ZStack {
                            QuadPalette.hover
                            Image(systemName: "music.note")
                                .font(.system(size: 40, weight: .ultraLight))
                                .foregroundStyle(QuadPalette.muted)
                        }
                        .frame(width: coverSide, height: coverSide)
                        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                    }
                }
            }
            .padding(.top, 12)
            .padding(.leading, 12)
            .padding(.bottom, 22)

            Text(title)
                .font(.system(size: 26, weight: .light))
                .tracking(-0.4)
                .foregroundStyle(.white)
                .lineLimit(2)

            Text(subtitle)
                .font(.system(size: 13))
                .foregroundStyle(QuadPalette.muted)
                .padding(.top, 5)

            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    QuadPrimaryPillButton(
                        accent: model.activeAccentColor,
                        height: 38,
                        horizontalPadding: 18,
                        disabled: !canPlay,
                        action: onPlay
                    ) {
                        Text("Слушать")
                    }

                    QuadGlassPillButton(
                        accent: model.activeAccentColor,
                        height: 38,
                        horizontalPadding: 16,
                        disabled: !canPlay,
                        action: onShuffle
                    ) {
                        Text("Перемешать")
                    }
                }
            }
            .padding(.top, 16)
        }
    }
}

/// Экран исполнителя, альбома или плейлиста (порт entity.js — та же 2-колоночная раскладка!).
struct EntityDetailView: View {
    let target: QuadEntityTarget
    @Environment(AppModel.self) private var model

    @State private var artistDetail: ArtistDetail?
    @State private var tracks: [Track] = []
    @State private var nextOffset: Int? = 0
    @State private var isLoading = false

    private var collectionForTarget: LibraryCollection {
        switch target {
        case .artist(let a):
            LibraryCollection(provider: a.provider, id: a.collectionId, collectionId: a.collectionId, group: .collections, title: a.title, count: 0, cover: a.cover)
        case .album(let a):
            LibraryCollection(provider: a.provider, id: a.collectionId, collectionId: a.collectionId, group: .albums, title: a.title, count: 0, cover: a.cover)
        case .playlist(let p):
            p
        }
    }

    private var displayTitle: String {
        switch target {
        case .artist(let a): artistDetail?.artist.title ?? a.title
        case .album(let a): a.title
        case .playlist(let p): p.title
        }
    }

    private var displaySubtitle: String {
        switch target {
        case .artist(let a):
            return artistDetail?.artist.subtitle ?? a.subtitle
        case .album(let a):
            return a.subtitle
        case .playlist(let p):
            let cnt = max(p.count, tracks.count)
            return "\(cnt) \(AppModel.plural(cnt, "трек", "трека", "треков"))"
        }
    }

    private var displayCover: URL? {
        switch target {
        case .artist(let a): artistDetail?.artist.cover ?? a.cover
        case .album(let a): a.cover
        case .playlist(let p): p.cover
        }
    }

    private var isArtist: Bool {
        if case .artist = target { return true }
        return false
    }

    var body: some View {
        HStack(alignment: .top, spacing: 40) {
            VStack(alignment: .leading, spacing: 0) {
                CollectionHeroHeader(
                    title: displayTitle,
                    subtitle: displaySubtitle,
                    cover: displayCover,
                    mosaicCovers: Array(Set(tracks.compactMap { $0.coverMedium ?? $0.cover }).prefix(4)),
                    isRound: isArtist,
                    canPlay: !tracks.isEmpty,
                    onPlay: { model.play(tracks: tracks, startingAt: 0) },
                    onShuffle: { model.play(tracks: tracks.shuffled(), startingAt: 0) }
                )

                Button("Назад") {
                    model.entityBack()
                }
                .font(.system(size: 13))
                .foregroundStyle(QuadPalette.muted)
                .buttonStyle(.plain)
                .padding(.top, 20)

                Spacer()
            }
            .frame(width: 248, alignment: .topLeading)

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if let albums = artistDetail?.albums, !albums.isEmpty {
                        AlbumShelf(title: "Альбомы", items: albums)
                    }
                    if let similar = artistDetail?.similar, !similar.isEmpty {
                        ArtistShelf(title: "Похожие", items: similar)
                    }

                    if !tracks.isEmpty {
                        LazyVStack(spacing: 1) {
                            ForEach(Array(tracks.enumerated()), id: \.element.key) { idx, track in
                                TrackRowView(
                                    index: idx,
                                    track: track,
                                    isCurrent: model.currentTrack?.key == track.key,
                                    isPlaying: model.player.isPlaying
                                ) {
                                    model.play(tracks: tracks, startingAt: idx)
                                }
                                .onAppear {
                                    if idx >= tracks.count - 12, nextOffset != nil, !isLoading {
                                        Task { await loadMore() }
                                    }
                                }
                            }
                        }
                    }

                    if isLoading {
                        ProgressView().controlSize(.small).frame(maxWidth: .infinity).padding()
                    }
                }
                .padding(.bottom, 24)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal, 28)
        .padding(.top, 14)
        .task(id: target.id) {
            artistDetail = nil
            tracks = []
            nextOffset = 0
            if case .artist(let a) = target {
                artistDetail = try? await model.loadArtistDetail(a)
            }
            await loadMore()
        }
    }

    private func loadMore() async {
        guard let offset = nextOffset, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        if let page = try? await model.loadCollectionPage(collectionForTarget, offset: offset) {
            let existing = Set(tracks.map(\.key))
            tracks.append(contentsOf: page.tracks.filter { !existing.contains($0.key) })
            nextOffset = page.nextOffset
        }
    }
}

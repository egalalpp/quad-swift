import QuadCore
import SwiftUI

/// Медиатека для iPhone: переключатель сервисов, главные коллекции и сворачиваемые разделы.
struct IOSLibraryView: View {
    @Environment(IOSAppModel.self) private var model
    @State private var showCreatePlaylist = false
    @State private var newPlaylistTitle = ""

    private var visibleCollections: [LibraryCollection] {
        guard let src = model.librarySource else { return model.libraryCollections }
        return model.libraryCollections.filter {
            $0.provider == src || $0.provider == .quad || $0.provider == .downloads
        }
    }

    private var pinnedCollections: [LibraryCollection] {
        visibleCollections.filter { $0.group == .liked || $0.group == .downloads }
    }

    private let groups: [(group: CollectionGroup, title: String, empty: String)] = [
        (.playlists, "Плейлисты", "Свои плейлисты появятся здесь"),
        (.albums, "Альбомы", "Добавленные альбомы появятся здесь"),
        (.collections, "Сборники", "Добавленные сборники появятся здесь")
    ]

    var body: some View {
        @Bindable var bindableModel = model

        NavigationStack(path: $bindableModel.libraryPath) {
            ZStack {
                model.background.color.ignoresSafeArea()

                if model.connectedCount == 0 && model.downloadedKeys.isEmpty && model.customPlaylists.isEmpty {
                    VStack(spacing: 16) {
                        Text("Подключи аккаунт, чтобы увидеть медиатеку")
                            .font(.system(size: 16, weight: .light))
                            .foregroundStyle(QuadPalette.muted)
                            .multilineTextAlignment(.center)
                        QuadPrimaryPillButton(accent: model.activeAccentColor, height: 42, horizontalPadding: 22) {
                            model.selectedTab = .settings
                        } label: {
                            Text("Подключить аккаунт")
                        }
                    }
                    .padding(28)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            IOSSourceSwitcherView(selection: $bindableModel.librarySource)
                                .padding(.horizontal, 16)

                            // Пин-раздел: Мне нравится, Скачанные, Лайки SoundCloud
                            VStack(spacing: 6) {
                                ForEach(pinnedCollections, id: \.uniqueKey) { col in
                                    collectionRow(col)
                                }
                            }
                            .padding(.horizontal, 12)

                            // Сворачиваемые группы: Плейлисты, Альбомы, Сборники
                            ForEach(groups, id: \.group) { spec in
                                let items = visibleCollections.filter { $0.group == spec.group }
                                let folded = model.foldedLibraryGroups.contains(spec.group)

                                VStack(alignment: .leading, spacing: 6) {
                                    Button {
                                        withAnimation(.easeOut(duration: 0.2)) {
                                            if folded { model.foldedLibraryGroups.remove(spec.group) }
                                            else { model.foldedLibraryGroups.insert(spec.group) }
                                        }
                                    } label: {
                                        HStack {
                                            Text(spec.title)
                                                .font(.system(size: 13, weight: .medium))
                                                .foregroundStyle(QuadPalette.muted)
                                            Spacer()
                                            Text("\(items.count)")
                                                .font(.system(size: 13).monospacedDigit())
                                                .foregroundStyle(QuadPalette.muted)
                                            Image(systemName: "chevron.down")
                                                .font(.system(size: 11, weight: .medium))
                                                .foregroundStyle(QuadPalette.muted)
                                                .rotationEffect(.degrees(folded ? -90 : 0))
                                        }
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 6)
                                    }
                                    .buttonStyle(.plain)

                                    if !folded {
                                        if items.isEmpty {
                                            Text(spec.empty)
                                                .font(.system(size: 13))
                                                .foregroundStyle(QuadPalette.muted.opacity(0.65))
                                                .padding(.horizontal, 16)
                                                .padding(.bottom, 6)
                                        } else {
                                            VStack(spacing: 4) {
                                                ForEach(items, id: \.uniqueKey) { col in
                                                    collectionRow(col)
                                                }
                                            }
                                            .padding(.horizontal, 12)
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.top, 8)
                        .padding(.bottom, 130)
                    }
                    .refreshable {
                        await model.refreshLibraryAndHome()
                    }
                }
            }
            .navigationTitle("Медиатека")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showCreatePlaylist = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .alert("Новый плейлист Quad", isPresented: $showCreatePlaylist) {
                TextField("Название", text: $newPlaylistTitle)
                Button("Создать") {
                    let t = newPlaylistTitle
                    newPlaylistTitle = ""
                    Task { _ = await model.createPlaylist(title: t) }
                }
                Button("Отмена", role: .cancel) { newPlaylistTitle = "" }
            }
            .navigationDestination(for: IOSEntityRoute.self) { route in
                IOSEntityDestinationView(route: route)
            }
        }
    }

    private func collectionRow(_ col: LibraryCollection) -> some View {
        NavigationLink(value: IOSEntityRoute.collection(col)) {
            HStack(spacing: 12) {
                if let cover = col.cover {
                    TrackArtworkView(url: cover, size: 52, cornerRadius: CGFloat(10 * model.roundness))
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: CGFloat(10 * model.roundness), style: .continuous)
                            .fill(QuadPalette.hover)
                        Image(systemName: col.provider == .downloads ? "arrow.down" : (col.group == .liked ? "heart" : "music.note.list"))
                            .font(.system(size: 18, weight: .light))
                            .foregroundStyle(model.activeAccentColor)
                    }
                    .frame(width: 52, height: 52)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(col.title)
                        .font(.system(size: 15, weight: .regular))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text("\(col.count) \(IOSAppModel.plural(col.count, "трек", "трека", "треков"))")
                        .font(.system(size: 13))
                        .foregroundStyle(QuadPalette.muted)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(QuadPalette.muted.opacity(0.6))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Экран коллекции, альбома или исполнителя с обложкой в 4 рамках (и мозаикой 2×2).
struct IOSEntityDestinationView: View {
    let route: IOSEntityRoute
    @Environment(IOSAppModel.self) private var model

    @State private var artistDetail: ArtistDetail?
    @State private var tracks: [Track] = []
    @State private var nextOffset: Int? = 0
    @State private var isLoading = false

    private var collectionForRoute: LibraryCollection {
        switch route {
        case .collection(let c): c
        case .artist(let a):
            LibraryCollection(provider: a.provider, id: a.collectionId, collectionId: a.collectionId, group: .collections, title: a.title, count: 0, cover: a.cover)
        case .album(let a):
            LibraryCollection(provider: a.provider, id: a.collectionId, collectionId: a.collectionId, group: .albums, title: a.title, count: 0, cover: a.cover)
        }
    }

    private var titleText: String {
        switch route {
        case .collection(let c): c.title
        case .artist(let a): artistDetail?.artist.title ?? a.title
        case .album(let a): a.title
        }
    }

    private var subtitleText: String {
        switch route {
        case .collection(let c):
            let cnt = max(c.count, tracks.count)
            return "\(cnt) \(IOSAppModel.plural(cnt, "трек", "трека", "треков"))"
        case .artist(let a):
            return artistDetail?.artist.subtitle ?? a.subtitle
        case .album(let a):
            return a.subtitle
        }
    }

    private var coverURL: URL? {
        switch route {
        case .collection(let c): c.cover
        case .artist(let a): artistDetail?.artist.cover ?? a.cover
        case .album(let a): a.cover
        }
    }

    private var isArtist: Bool {
        if case .artist = route { return true }
        return false
    }

    private var isCustomPlaylist: Bool {
        if case .collection(let c) = route { return c.provider == .quad }
        return false
    }

    private var mosaicCovers: [URL] {
        var seen: Set<URL> = []
        var res: [URL] = []
        for t in tracks {
            if let u = t.coverMedium ?? t.cover, seen.insert(u).inserted {
                res.append(u)
                if res.count == 4 { break }
            }
        }
        return res
    }

    var body: some View {
        ZStack {
            model.background.color.ignoresSafeArea()
            IOSCoverAmbientGlow(url: coverURL ?? mosaicCovers.first, opacity: model.glowIntensity * 0.65)

            ScrollView {
                VStack(spacing: 22) {
                    // Чистая обложка без лишних рамок/линий вокруг
                    VStack(spacing: 14) {
                        let coverSide: CGFloat = 216
                        let radius: CGFloat = isArtist ? coverSide / 2 : CGFloat(16 * model.roundness)

                        Group {
                            if let coverURL {
                                TrackArtworkView(url: coverURL, size: coverSide, cornerRadius: radius)
                            } else if mosaicCovers.count == 4 {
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
                                        .font(.system(size: 46, weight: .ultraLight))
                                        .foregroundStyle(QuadPalette.muted)
                                }
                                .frame(width: coverSide, height: coverSide)
                                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                            }
                        }
                        .shadow(color: .black.opacity(0.45), radius: 24, y: 12)
                        .padding(.top, 16)

                        VStack(spacing: 4) {
                            Text(titleText)
                                .font(.system(size: 24, weight: .light))
                                .foregroundStyle(.white)
                                .multilineTextAlignment(.center)
                            Text(subtitleText)
                                .font(.system(size: 13))
                                .foregroundStyle(QuadPalette.muted)
                        }
                        .padding(.horizontal, 20)

                        GlassEffectContainer(spacing: 10) {
                            HStack(spacing: 10) {
                                QuadPrimaryPillButton(accent: model.activeAccentColor, height: 42, horizontalPadding: 24, disabled: tracks.isEmpty) {
                                    model.play(tracks: tracks, startingAt: 0)
                                } label: {
                                    Label("Слушать", systemImage: "play.fill")
                                }

                                QuadGlassPillButton(accent: model.activeAccentColor, height: 42, horizontalPadding: 20, disabled: tracks.isEmpty) {
                                    model.play(tracks: tracks.shuffled(), startingAt: 0)
                                } label: {
                                    Label("Перемешать", systemImage: "shuffle")
                                }
                            }
                        }
                    }

                    if let albums = artistDetail?.albums, !albums.isEmpty {
                        IOSAlbumShelf(title: "Альбомы", items: albums)
                    }
                    if let similar = artistDetail?.similar, !similar.isEmpty {
                        IOSArtistShelf(title: "Похожие", items: similar)
                    }

                    if tracks.isEmpty && !isLoading {
                        Text("Здесь пока пусто")
                            .font(.system(size: 14))
                            .foregroundStyle(QuadPalette.muted)
                            .padding(.top, 40)
                    } else {
                        LazyVStack(spacing: 2) {
                            ForEach(Array(tracks.enumerated()), id: \.element.key) { idx, track in
                                IOSTrackRowView(
                                    track: track,
                                    isCurrent: model.currentTrack?.key == track.key,
                                    isPlaying: model.player.isPlaying,
                                    onRemoveFromPlaylist: isCustomPlaylist ? {
                                        Task {
                                            await model.toggleTrackInPlaylist(playlistId: collectionForRoute.collectionId, track: track)
                                            tracks.removeAll { $0.key == track.key }
                                        }
                                    } : nil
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
                        ProgressView().padding()
                    }
                }
                .padding(.bottom, 130)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .task(id: collectionForRoute.uniqueKey) {
            artistDetail = nil
            tracks = []
            nextOffset = 0
            if case .artist(let a) = route {
                artistDetail = try? await model.loadArtistDetail(a)
            }
            await loadMore()
        }
    }

    private func loadMore() async {
        guard let offset = nextOffset, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        if let page = try? await model.loadCollectionPage(collectionForRoute, offset: offset) {
            let existing = Set(tracks.map(\.key))
            tracks.append(contentsOf: page.tracks.filter { !existing.contains($0.key) })
            nextOffset = page.nextOffset
        }
    }
}

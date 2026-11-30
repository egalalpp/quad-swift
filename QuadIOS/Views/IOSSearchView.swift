import QuadCore
import SwiftUI

/// Единый поиск для iPhone, интегрированный в iOS 26 Tab(role: .search) + .searchable.
struct IOSSearchView: View {
    @Environment(IOSAppModel.self) private var model

    var body: some View {
        @Bindable var bindableModel = model
        let isEmpty = model.searchResults.best == nil
            && model.searchResults.tracks.isEmpty
            && model.searchResults.artists.isEmpty
            && model.searchResults.albums.isEmpty

        NavigationStack(path: $bindableModel.searchPath) {
            ZStack {
                model.background.color.ignoresSafeArea()

                if model.isSearching && isEmpty {
                    ProgressView().controlSize(.large)
                } else if isEmpty {
                    VStack(spacing: 18) {
                        Text(idleTitle)
                            .font(.system(size: 20, weight: .light))
                            .foregroundStyle(QuadPalette.muted)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 28)

                        if model.connectedCount > 0 && !model.recentSearches.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                GlassEffectContainer(spacing: 8) {
                                    HStack(spacing: 8) {
                                        ForEach(model.recentSearches, id: \.self) { query in
                                            QuadGlassPillButton(accent: model.activeAccentColor, height: 34, horizontalPadding: 14) {
                                                model.searchQuery = query
                                                Task { await model.performSearch() }
                                            } label: {
                                                Text(query)
                                            }
                                        }
                                    }
                                    .padding(.horizontal, 20)
                                }
                            }
                        }
                    }
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 24) {
                            IOSSourceSwitcherView(selection: $bindableModel.searchSource) {
                                if !model.searchQuery.isEmpty { Task { await model.performSearch() } }
                            }
                            .padding(.horizontal, 16)

                            if let best = model.searchResults.best {
                                bestCard(best)
                                    .padding(.horizontal, 16)
                            }

                            if !model.searchResults.tracks.isEmpty {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("Треки")
                                        .font(.system(size: 13))
                                        .foregroundStyle(QuadPalette.muted)
                                        .padding(.horizontal, 16)
                                    LazyVStack(spacing: 2) {
                                        ForEach(Array(model.searchResults.tracks.prefix(8).enumerated()), id: \.element.key) { idx, track in
                                            IOSTrackRowView(
                                                track: track,
                                                isCurrent: model.currentTrack?.key == track.key,
                                                isPlaying: model.player.isPlaying
                                            ) {
                                                model.rememberSearch(model.searchQuery)
                                                model.play(tracks: model.searchResults.tracks, startingAt: idx)
                                            }
                                        }
                                    }
                                }
                            }

                            if !model.searchResults.artists.isEmpty {
                                IOSArtistShelf(title: "Исполнители", items: model.searchResults.artists) {
                                    model.rememberSearch(model.searchQuery)
                                }
                            }

                            if !model.searchResults.albums.isEmpty {
                                IOSAlbumShelf(title: "Альбомы", items: model.searchResults.albums) {
                                    model.rememberSearch(model.searchQuery)
                                }
                            }

                            if model.searchResults.tracks.count > 8 {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("Ещё треки")
                                        .font(.system(size: 13))
                                        .foregroundStyle(QuadPalette.muted)
                                        .padding(.horizontal, 16)
                                    LazyVStack(spacing: 2) {
                                        ForEach(Array(model.searchResults.tracks.dropFirst(8).enumerated()), id: \.element.key) { offset, track in
                                            let realIdx = 8 + offset
                                            IOSTrackRowView(
                                                track: track,
                                                isCurrent: model.currentTrack?.key == track.key,
                                                isPlaying: model.player.isPlaying
                                            ) {
                                                model.rememberSearch(model.searchQuery)
                                                model.play(tracks: model.searchResults.tracks, startingAt: realIdx)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.top, 8)
                        .padding(.bottom, 120)
                    }
                }
            }
            .navigationTitle("Поиск")
            .searchable(text: $bindableModel.searchQuery, prompt: "Трек, альбом или исполнитель")
            .navigationDestination(for: IOSEntityRoute.self) { route in
                IOSEntityDestinationView(route: route)
            }
        }
    }

    private var idleTitle: String {
        if model.connectedCount == 0 { return "Подключи аккаунт в Настройках, чтобы искать музыку" }
        return model.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Найди трек, альбом или исполнителя"
            : "Ничего не нашлось"
    }

    @ViewBuilder
    private func bestCard(_ best: SearchBest) -> some View {
        Button {
            model.rememberSearch(model.searchQuery)
            switch best {
            case .track(let t):
                if let idx = model.searchResults.tracks.firstIndex(where: { $0.key == t.key }) {
                    model.play(tracks: model.searchResults.tracks, startingAt: idx)
                } else {
                    model.play(tracks: [t], startingAt: 0)
                }
            case .artist(let a): model.openEntity(.artist(a))
            case .album(let a): model.openEntity(.album(a))
            }
        } label: {
            HStack(spacing: 14) {
                switch best {
                case .track(let t):
                    TrackArtworkView(url: t.coverMedium ?? t.cover, size: 68, cornerRadius: CGFloat(10 * model.roundness))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Лучший результат · Трек").font(.caption).foregroundStyle(QuadPalette.muted)
                        Text(t.title).font(.headline).foregroundStyle(.white).lineLimit(1)
                        Text(t.artists).font(.subheadline).foregroundStyle(QuadPalette.muted).lineLimit(1)
                    }
                case .artist(let a):
                    TrackArtworkView(url: a.cover, size: 68, cornerRadius: 34)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Лучший результат · Исполнитель").font(.caption).foregroundStyle(QuadPalette.muted)
                        Text(a.title).font(.headline).foregroundStyle(.white).lineLimit(1)
                        Text(a.subtitle).font(.subheadline).foregroundStyle(QuadPalette.muted).lineLimit(1)
                    }
                case .album(let a):
                    TrackArtworkView(url: a.cover, size: 68, cornerRadius: CGFloat(10 * model.roundness))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Лучший результат · Альбом").font(.caption).foregroundStyle(QuadPalette.muted)
                        Text(a.title).font(.headline).foregroundStyle(.white).lineLimit(1)
                        Text(a.subtitle).font(.subheadline).foregroundStyle(QuadPalette.muted).lineLimit(1)
                    }
                }
                Spacer()
                Image(systemName: "play.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(.black)
                    .frame(width: 34, height: 34)
                    .background(model.activeAccentColor, in: Circle())
            }
            .padding(14)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct IOSArtistShelf: View {
    let title: String
    let items: [ArtistItem]
    var onSelect: (() -> Void)? = nil
    @Environment(IOSAppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 13))
                .foregroundStyle(QuadPalette.muted)
                .padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(items) { artist in
                        Button {
                            onSelect?()
                            model.openEntity(.artist(artist))
                        } label: {
                            VStack(spacing: 8) {
                                TrackArtworkView(url: artist.cover, size: 104, cornerRadius: 52)
                                Text(artist.title).font(.system(size: 13)).foregroundStyle(QuadPalette.text).lineLimit(1).frame(width: 104)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }
}

struct IOSAlbumShelf: View {
    let title: String
    let items: [AlbumItem]
    var onSelect: (() -> Void)? = nil
    @Environment(IOSAppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 13))
                .foregroundStyle(QuadPalette.muted)
                .padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(items) { album in
                        Button {
                            onSelect?()
                            model.openEntity(.album(album))
                        } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                TrackArtworkView(url: album.cover, size: 128, cornerRadius: CGFloat(10 * model.roundness))
                                Text(album.title).font(.system(size: 13)).foregroundStyle(QuadPalette.text).lineLimit(1)
                                Text(album.subtitle).font(.system(size: 11)).foregroundStyle(QuadPalette.muted).lineLimit(1)
                            }
                            .frame(width: 128, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }
}

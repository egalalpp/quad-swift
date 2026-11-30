import QuadCore
import SwiftUI

/// Экран поиска 1 в 1 как в search.js + collections.css:
/// двухколоночный верхний блок (Лучший результат слева + 8 треков справа), полки артистов/альбомов, Ещё треки.
struct SearchView: View {
    @Environment(AppModel.self) private var model

    private let topTracksCount = 8

    var body: some View {
        let isEmpty = model.searchResults.best == nil
            && model.searchResults.tracks.isEmpty
            && model.searchResults.artists.isEmpty
            && model.searchResults.albums.isEmpty

        if model.isSearching && isEmpty {
            VStack {
                Spacer()
                ProgressView().controlSize(.regular)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if isEmpty {
            VStack(spacing: 20) {
                Spacer()
                Text(idleTitle)
                    .font(.system(size: 24, weight: .light))
                    .foregroundStyle(QuadPalette.text)
                    .multilineTextAlignment(.center)

                if model.connectedCount > 0 && !model.recentSearches.isEmpty {
                    GlassEffectContainer(spacing: 8) {
                        HStack(spacing: 8) {
                            ForEach(model.recentSearches.prefix(6), id: \.self) { query in
                                QuadGlassPillButton(accent: model.activeAccentColor, height: 32, horizontalPadding: 14) {
                                    model.searchQuery = query
                                    Task { await model.performSearch() }
                                } label: {
                                    Text(query)
                                }
                            }
                        }
                    }
                }
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(28)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    let topResult = model.searchResults.best ?? model.searchResults.tracks.first.map { .track($0) }
                    if let topResult {
                        HStack(alignment: .top, spacing: 36) {
                            BestResultCard(best: topResult, allTracks: model.searchResults.tracks)
                                .frame(width: 260)

                            VStack(alignment: .leading, spacing: 10) {
                                Text("Треки")
                                    .font(.system(size: 13))
                                    .foregroundStyle(QuadPalette.muted)
                                LazyVStack(spacing: 1) {
                                    ForEach(Array(model.searchResults.tracks.prefix(topTracksCount).enumerated()), id: \.element.key) { idx, track in
                                        TrackRowView(
                                            index: idx,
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
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }

                    if !model.searchResults.artists.isEmpty {
                        ArtistShelf(title: "Исполнители", items: model.searchResults.artists) {
                            model.rememberSearch(model.searchQuery)
                        }
                    }

                    if !model.searchResults.albums.isEmpty {
                        AlbumShelf(title: "Альбомы", items: model.searchResults.albums) {
                            model.rememberSearch(model.searchQuery)
                        }
                    }

                    if model.searchResults.tracks.count > topTracksCount {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Ещё треки")
                                .font(.system(size: 13))
                                .foregroundStyle(QuadPalette.muted)
                            LazyVStack(spacing: 1) {
                                ForEach(Array(model.searchResults.tracks.dropFirst(topTracksCount).enumerated()), id: \.element.key) { offset, track in
                                    let realIdx = topTracksCount + offset
                                    TrackRowView(
                                        index: realIdx,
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
                .padding(.horizontal, 28)
                .padding(.vertical, 16)
            }
            .opacity(model.isSearching ? 0.6 : 1)
        }
    }

    private var idleTitle: String {
        if model.connectedCount == 0 { return "Подключи аккаунт, чтобы искать музыку" }
        return model.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Найди трек, альбом или исполнителя"
            : "Ничего не нашлось"
    }
}

private struct BestResultCard: View {
    let best: SearchBest
    let allTracks: [Track]
    @Environment(AppModel.self) private var model
    @State private var hovered = false

    var body: some View {
        Button(action: open) {
            ZStack(alignment: .bottomTrailing) {
                VStack(alignment: .leading, spacing: 4) {
                    coverView
                        .padding(.bottom, 10)
                    Text(kindLabel)
                        .font(.system(size: 12))
                        .foregroundStyle(QuadPalette.muted)
                    Text(titleText)
                        .font(.system(size: 22, weight: .light))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    Text(subtitleText)
                        .font(.system(size: 13))
                        .foregroundStyle(QuadPalette.muted)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                // Плавающая кнопка Play при наведении (.best-play)
                Circle()
                    .fill(model.activeAccentColor)
                    .frame(width: 42, height: 42)
                    .overlay(
                        Image(systemName: "play.fill")
                            .font(.system(size: 15))
                            .foregroundStyle(.black)
                    )
                    .opacity(hovered ? 1 : 0)
                    .offset(y: hovered ? 0 : 8)
                    .scaleEffect(hovered ? 1 : 0.9)
                    .animation(.spring(duration: 0.25), value: hovered)
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.white.opacity(hovered ? 0.10 : 0.06))
            )
            .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .offset(y: hovered ? -2 : 0)
            .animation(.easeOut(duration: 0.2), value: hovered)
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
    }

    @ViewBuilder
    private var coverView: some View {
        switch best {
        case .artist(let a):
            HStack {
                Spacer()
                TrackArtworkView(url: a.cover, size: 170, cornerRadius: 85)
                Spacer()
            }
        case .track(let t):
            TrackArtworkView(url: t.coverMedium ?? t.cover, size: 228, cornerRadius: CGFloat(10.0 * model.roundness))
        case .album(let a):
            TrackArtworkView(url: a.cover, size: 228, cornerRadius: CGFloat(10.0 * model.roundness))
        }
    }

    private var kindLabel: String {
        switch best {
        case .track: "Лучший результат · Трек"
        case .artist: "Лучший результат · Исполнитель"
        case .album: "Лучший результат · Альбом"
        }
    }

    private var titleText: String {
        switch best {
        case .track(let t): t.title
        case .artist(let a): a.title
        case .album(let a): a.title
        }
    }

    private var subtitleText: String {
        switch best {
        case .track(let t): t.artists
        case .artist(let a): a.subtitle
        case .album(let a): a.subtitle
        }
    }

    private func open() {
        model.rememberSearch(model.searchQuery)
        switch best {
        case .track(let t):
            if let idx = allTracks.firstIndex(where: { $0.key == t.key }) {
                model.play(tracks: allTracks, startingAt: idx)
            } else {
                model.play(tracks: [t], startingAt: 0)
            }
        case .artist(let a):
            model.openEntity(.artist(a))
        case .album(let a):
            model.openEntity(.album(a))
        }
    }
}

struct ArtistShelf: View {
    let title: String
    let items: [ArtistItem]
    var onSelect: (() -> Void)? = nil
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 13))
                .foregroundStyle(QuadPalette.muted)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    ForEach(items) { artist in
                        Button {
                            onSelect?()
                            model.openEntity(.artist(artist))
                        } label: {
                            VStack(spacing: 8) {
                                TrackArtworkView(url: artist.cover, size: 112, cornerRadius: 56)
                                Text(artist.title)
                                    .font(.system(size: 13))
                                    .foregroundStyle(QuadPalette.text)
                                    .lineLimit(1)
                                    .frame(width: 112)
                                Text(artist.subtitle)
                                    .font(.system(size: 11))
                                    .foregroundStyle(QuadPalette.muted)
                                    .lineLimit(1)
                                    .frame(width: 112)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

struct AlbumShelf: View {
    let title: String
    let items: [AlbumItem]
    var onSelect: (() -> Void)? = nil
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 13))
                .foregroundStyle(QuadPalette.muted)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    ForEach(items) { album in
                        Button {
                            onSelect?()
                            model.openEntity(.album(album))
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                TrackArtworkView(url: album.cover, size: 128, cornerRadius: CGFloat(10.0 * model.roundness))
                                Text(album.title)
                                    .font(.system(size: 13))
                                    .foregroundStyle(QuadPalette.text)
                                    .lineLimit(1)
                                Text(album.subtitle)
                                    .font(.system(size: 11))
                                    .foregroundStyle(QuadPalette.muted)
                                    .lineLimit(1)
                            }
                            .frame(width: 128, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

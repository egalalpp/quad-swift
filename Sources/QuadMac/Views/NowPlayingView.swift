import QuadCore
import SwiftUI

/// Полноэкранная страница трека 1 в 1 (track-page.css + track-page.js) с перетаскиваемым разделителем и Liquid Glass.
struct TrackPageOverlay: View {
    @Environment(AppModel.self) private var model
    @State private var hoverDivider = false
    @State private var dragStartSplit: CGFloat? = nil
    @State private var showPlaylistPopover = false

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let usableW = max(400, w - 104 - 53)
            let leftW = min(usableW * 0.68, max(240, usableW * model.pageSplit))
            let coverSize = min(340, max(190, min(leftW - 28, h - 290)))

            ZStack {
                model.background.color

                if let track = model.currentTrack {
                    CoverAmbientGlow(url: track.coverLarge ?? track.coverMedium, opacity: model.glowIntensity * 1.1)
                }

                // Кнопка закрытия слева сверху рядом со светофором macOS (left: 84px)
                VStack {
                    HStack {
                        QuadGlassCircleButton(size: 28) {
                            withAnimation(.easeOut(duration: 0.28)) {
                                model.showTrackPage = false
                            }
                        } label: {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .padding(.leading, 84)
                        .padding(.top, 10)
                        Spacer()
                    }
                    Spacer()
                }

                if let track = model.currentTrack {
                    HStack(spacing: 20) {
                        // Левая колонка (.page-info)
                        VStack(alignment: .center, spacing: 0) {
                            Spacer(minLength: 10)

                            QuadCoverFrame(size: coverSize) {
                                TrackArtworkView(
                                    url: track.coverLarge ?? track.coverMedium,
                                    size: coverSize,
                                    cornerRadius: CGFloat(10.0 * model.roundness)
                                )
                                .shadow(color: .black.opacity(0.55), radius: 28, y: 12)
                            }
                            .padding(.bottom, 24)

                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 8) {
                                    Text(track.title)
                                        .font(.system(size: 20, weight: .medium))
                                        .foregroundStyle(.white)
                                        .lineLimit(2)

                                    Spacer(minLength: 4)

                                    GlassEffectContainer(spacing: 6) {
                                        HStack(spacing: 6) {
                                            QuadGlassCircleButton(size: 28) {
                                                Task { await model.toggleLike(track) }
                                            } label: {
                                                Image(systemName: model.isLiked(track) ? "heart.fill" : "heart")
                                                    .font(.system(size: 12))
                                                    .foregroundStyle(model.isLiked(track) ? model.activeAccentColor : QuadPalette.muted)
                                            }

                                            QuadGlassCircleButton(size: 28) {
                                                showPlaylistPopover = true
                                            } label: {
                                                Image(systemName: "plus")
                                                    .font(.system(size: 12))
                                                    .foregroundStyle(QuadPalette.muted)
                                            }
                                            .popover(isPresented: $showPlaylistPopover, arrowEdge: .bottom) {
                                                PlaylistMenuPopover(track: track).environment(model)
                                            }

                                            if track.canDownload {
                                                let saved = model.downloadedKeys.contains(track.key)
                                                let saving = model.downloadingKeys.contains(track.key)
                                                QuadGlassCircleButton(size: 28, disabled: saved || saving) {
                                                    Task { await model.downloadTrack(track) }
                                                } label: {
                                                    Image(systemName: saved ? "checkmark" : "arrow.down")
                                                        .font(.system(size: 11))
                                                        .foregroundStyle(saved ? model.activeAccentColor : QuadPalette.muted)
                                                }
                                            }

                                            QuadGlassCircleButton(size: 28) {
                                                withAnimation(.easeOut(duration: 0.25)) {
                                                    model.showTrackPage = false
                                                }
                                                model.navigate(to: .wave)
                                                Task { await model.startWave(from: track) }
                                            } label: {
                                                Image(systemName: "waveform")
                                                    .font(.system(size: 11))
                                                    .foregroundStyle(QuadPalette.muted)
                                            }
                                            .help("Волна по этому треку")
                                        }
                                    }
                                }

                                ArtistLinksRow(track: track, fontSize: 14)

                                // Полные детали трека (.page-details)
                                VStack(alignment: .leading, spacing: 5) {
                                    if let album = track.album, !album.isEmpty {
                                        detailRow("Альбом") {
                                            if let alId = track.albumId {
                                                Button(album) {
                                                    let sub = [track.artists, track.year.map(String.init)].compactMap { $0 }.joined(separator: " · ")
                                                    model.openEntity(.album(AlbumItem(
                                                        provider: track.provider,
                                                        id: alId,
                                                        collectionId: "album:\(alId)",
                                                        title: album,
                                                        subtitle: sub,
                                                        cover: track.coverMedium
                                                    )))
                                                }
                                                .buttonStyle(.plain)
                                                .foregroundStyle(QuadPalette.text.opacity(0.9))
                                            } else {
                                                Text(album).foregroundStyle(QuadPalette.text.opacity(0.85))
                                            }
                                        }
                                    }
                                    if let year = track.year { detailTextRow("Год", String(year)) }
                                    if let genre = track.genre, !genre.isEmpty { detailTextRow("Жанр", AppModel.genreDisplayName(genre)) }
                                    if let label = track.label, !label.isEmpty { detailTextRow("Лейбл", label) }
                                    if let writers = model.currentLyrics?.writers, !writers.isEmpty {
                                        detailTextRow("Авторы", writers.joined(separator: ", "))
                                    }
                                    if let src = model.currentLyrics?.source { detailTextRow("Текст", src) }
                                    if !model.player.streamQuality.isEmpty { detailTextRow("Качество", model.player.streamQuality) }
                                    detailTextRow("Сервис", track.providerName)
                                }
                                .padding(.top, 14)
                            }
                            .frame(width: coverSize, alignment: .leading)

                            Spacer(minLength: 10)
                        }
                        .frame(width: leftW)

                        // Перетаскиваемый вертикальный разделитель (.page-divider)
                        ZStack {
                            QuadHairline(
                                axis: .vertical,
                                color: hoverDivider ? model.activeAccentColor.opacity(0.5) : QuadPalette.line
                            )
                            Capsule()
                                .fill(model.activeAccentColor)
                                .frame(width: 3, height: 44)
                                .shadow(color: model.activeAccentColor.opacity(0.6), radius: 8)
                                .opacity(hoverDivider ? 1 : 0)
                                .scaleEffect(y: hoverDivider ? 1 : 0.4)
                                .animation(.easeOut(duration: 0.2), value: hoverDivider)
                        }
                        .frame(width: 13)
                        .padding(.vertical, 28)
                        .contentShape(Rectangle())
                        .onHover { inside in
                            hoverDivider = inside
                            if inside { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
                        }
                        .onTapGesture(count: 2) {
                            withAnimation(.spring(duration: 0.35)) { model.pageSplit = 0.42 }
                        }
                        .gesture(
                            DragGesture(coordinateSpace: .global)
                                .onChanged { val in
                                    if dragStartSplit == nil { dragStartSplit = model.pageSplit }
                                    let delta = val.translation.width / usableW
                                    model.pageSplit = min(0.68, max(0.28, (dragStartSplit ?? 0.42) + delta))
                                }
                                .onEnded { _ in dragStartSplit = nil }
                        )

                        // Правая колонка: текст песни (.page-lyrics)
                        lyricsColumn
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .padding(.top, 44)
                    .padding(.horizontal, 52)
                    .padding(.bottom, 100)
                }
            }
            .frame(width: w, height: h)
            .clipped()
        }
    }

    private func detailTextRow(_ label: String, _ value: String) -> some View {
        detailRow(label) {
            Text(value)
                .foregroundStyle(QuadPalette.text.opacity(0.85))
                .lineLimit(1)
        }
    }

    private func detailRow<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(QuadPalette.muted)
                .frame(width: 72, alignment: .leading)
            content()
                .font(.system(size: 12))
        }
    }

    private var activeLyricIndex: Int? {
        guard let lyrics = model.currentLyrics, lyrics.synced else { return nil }
        let now = model.player.currentTime + 0.15
        return lyrics.lines.lastIndex { ($0.time ?? .infinity) <= now }
    }

    @ViewBuilder
    private var lyricsColumn: some View {
        if model.isLoadingLyrics {
            VStack {
                Spacer()
                Text("Загрузка")
                    .font(.system(size: 14))
                    .foregroundStyle(QuadPalette.muted)
                Spacer()
            }
        } else if let lyrics = model.currentLyrics, !lyrics.lines.isEmpty {
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 18) {
                        ForEach(Array(lyrics.lines.enumerated()), id: \.element.id) { idx, line in
                            let isActive = lyrics.synced && activeLyricIndex == idx
                            let distance = activeLyricIndex.map { abs(idx - $0) } ?? 0
                            let inactiveOpacity = lyrics.synced ? max(0.16, 0.36 - Double(distance) * 0.04) : 0.78

                            Text(line.text)
                                .font(.system(size: isActive ? 29 : 22, weight: isActive ? .semibold : .regular, design: .rounded))
                                .foregroundStyle(isActive ? Color.white : Color.white.opacity(inactiveOpacity))
                                .shadow(color: isActive ? model.activeAccentColor.opacity(0.35) : .clear, radius: 14)
                                .animation(.easeOut(duration: 0.28), value: isActive)
                                .id(line.id)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    if let t = line.time { model.player.seek(to: t) }
                                }
                        }
                    }
                    .padding(.vertical, 72)
                    .padding(.horizontal, 12)
                }
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.0),
                            .init(color: .black, location: 0.10),
                            .init(color: .black, location: 0.88),
                            .init(color: .clear, location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .onChange(of: activeLyricIndex) { _, newIdx in
                    guard let newIdx, lyrics.lines.indices.contains(newIdx) else { return }
                    withAnimation(.easeInOut(duration: 0.45)) {
                        proxy.scrollTo(lyrics.lines[newIdx].id, anchor: .center)
                    }
                }
            }
        } else {
            VStack {
                Spacer()
                Text("Текста нет")
                    .font(.system(size: 15, weight: .light))
                    .foregroundStyle(QuadPalette.muted)
                Spacer()
            }
        }
    }
}

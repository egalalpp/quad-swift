import QuadCore
import SwiftUI

/// Полноэкранный экран трека iOS 26 Liquid Glass: Трек (в 4 рамках) + Синхронизированный текст + Очередь + AirPlay.
struct IOSNowPlayingSheet: View {
    enum PageMode: String, CaseIterable, Identifiable {
        case track = "Трек"
        case lyrics = "Текст"
        case queue = "Очередь"
        var id: String { rawValue }
    }

    @Environment(IOSAppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var mode: PageMode = .track
    @State private var isScrubbing = false
    @State private var scrubFraction: Double = 0
    @Namespace private var tabNS

    var body: some View {
        ZStack {
            model.background.color.ignoresSafeArea()

            if let track = model.currentTrack {
                IOSCoverAmbientGlow(url: track.coverLarge ?? track.coverMedium, opacity: max(0.22, model.glowIntensity * 1.1))
            }

            VStack(spacing: 0) {
                // Верхний переключатель режимов в Liquid Glass
                HStack {
                    QuadGlassCircleButton(size: 36) {
                        dismiss()
                    } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 14, weight: .semibold))
                    }

                    Spacer()

                    GlassEffectContainer(spacing: 6) {
                        HStack(spacing: 4) {
                            ForEach(PageMode.allCases) { item in
                                QuadGlassPillButton(
                                    active: mode == item,
                                    accent: model.activeAccentColor,
                                    height: 34,
                                    horizontalPadding: 14
                                ) {
                                    withAnimation(.snappy) { mode = item }
                                } label: {
                                    Text(item.rawValue)
                                }
                                .glassEffectID("np-\(item.rawValue)", in: tabNS)
                            }
                        }
                    }

                    Spacer()

                    AirPlayRoutePickerView(tintColor: .white)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.85))
                        .glassEffect(.regular.interactive(), in: Circle())
                }
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 10)

                if let track = model.currentTrack {
                    switch mode {
                    case .track:
                        trackTabView(track)
                    case .lyrics:
                        lyricsTabView
                    case .queue:
                        queueTabView
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Вкладка «Трек»

    private func trackTabView(_ track: Track) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 24) {
                Spacer(minLength: 6)

                QuadCoverFrame(size: 286) {
                    TrackArtworkView(
                        url: track.coverLarge ?? track.coverMedium,
                        size: 286,
                        cornerRadius: CGFloat(14 * model.roundness)
                    )
                    .shadow(color: .black.opacity(0.55), radius: 28, y: 14)
                    .scaleEffect(model.player.isPlaying ? 1.0 : 0.94)
                    .animation(.spring(duration: 0.45), value: model.player.isPlaying)
                }
                .padding(.top, 12)

                // Название, артист и лайк
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(track.title)
                            .font(.system(size: 21, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(2)

                        Button {
                            if let first = track.artistList.first {
                                model.openEntity(.artist(ArtistItem(
                                    provider: track.provider,
                                    id: first.id,
                                    collectionId: "artist:\(first.id)",
                                    title: first.name,
                                    subtitle: "Исполнитель",
                                    cover: nil
                                )))
                            }
                        } label: {
                            Text(track.artists)
                                .font(.system(size: 15))
                                .foregroundStyle(QuadPalette.muted)
                                .lineLimit(1)
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer()

                    QuadGlassCircleButton(size: 40) {
                        Task { await model.toggleLike(track) }
                    } label: {
                        Image(systemName: model.isLiked(track) ? "heart.fill" : "heart")
                            .font(.system(size: 17))
                            .foregroundStyle(model.isLiked(track) ? model.activeAccentColor : .white)
                    }
                }
                .padding(.horizontal, 24)

                // Фирменная тонкая полоса прогресса Quad
                VStack(spacing: 6) {
                    GeometryReader { geo in
                        let w = max(geo.size.width, 1)
                        let frac = isScrubbing ? scrubFraction : model.player.progress
                        ZStack(alignment: .leading) {
                            QuadHairline(axis: .horizontal, color: Color.white.opacity(0.22))

                            Rectangle()
                                .fill(model.activeAccentColor)
                                .frame(width: w * frac, height: isScrubbing ? 3 : 2)

                            let dot: CGFloat = isScrubbing ? 14 : 9
                            Circle()
                                .fill(model.activeAccentColor)
                                .frame(width: dot, height: dot)
                                .shadow(color: model.activeAccentColor.opacity(0.7), radius: 6)
                                .offset(x: max(0, min(w, w * frac)) - dot / 2)
                        }
                        .frame(height: 24)
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { val in
                                    isScrubbing = true
                                    scrubFraction = min(1, max(0, val.location.x / w))
                                }
                                .onEnded { val in
                                    let f = min(1, max(0, val.location.x / w))
                                    model.player.seek(to: model.player.duration * f)
                                    isScrubbing = false
                                }
                        )
                    }
                    .frame(height: 24)

                    HStack {
                        let shown = isScrubbing ? scrubFraction * model.player.duration : model.player.currentTime
                        Text(formatDuration(shown))
                        Spacer()
                        if !model.player.streamQuality.isEmpty {
                            Text(model.player.streamQuality)
                                .foregroundStyle(QuadPalette.muted.opacity(0.7))
                        }
                        Spacer()
                        Text(formatDuration(model.player.duration))
                    }
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(QuadPalette.muted)
                }
                .padding(.horizontal, 24)

                // Кнопки управления Liquid Glass
                GlassEffectContainer(spacing: 22) {
                    HStack(spacing: 26) {
                        QuadGlassCircleButton(size: 48) {
                            model.previousTrack()
                        } label: {
                            Image(systemName: "backward.end.fill")
                                .font(.system(size: 18))
                        }

                        QuadGlassCircleButton(size: 68) {
                            model.player.togglePlayPause()
                        } label: {
                            if model.player.isBuffering {
                                ProgressView().tint(.white)
                            } else {
                                Image(systemName: model.player.isPlaying ? "pause.fill" : "play.fill")
                                    .font(.system(size: 26))
                                    .offset(x: model.player.isPlaying ? 0 : 2)
                            }
                        }

                        QuadGlassCircleButton(size: 48, disabled: !model.hasNextTrack) {
                            model.nextTrack()
                        } label: {
                            Image(systemName: "forward.end.fill")
                                .font(.system(size: 18))
                        }
                    }
                }

                // Дополнительные действия (Не нравится / Волна от трека / + Плейлист / Скачать / Поделиться)
                GlassEffectContainer(spacing: 12) {
                    HStack(spacing: 12) {
                        QuadGlassCircleButton(size: 42) {
                            Task { await model.dislikeTrack(track) }
                        } label: {
                            Image(systemName: "nosign").font(.system(size: 15))
                        }

                        QuadGlassCircleButton(size: 42) {
                            dismiss()
                            model.selectedTab = .wave
                            Task { await model.startWave(from: track) }
                        } label: {
                            Image(systemName: "waveform").font(.system(size: 15))
                        }

                        QuadGlassCircleButton(size: 42) {
                            model.playlistSheetTrack = track
                        } label: {
                            Image(systemName: "plus").font(.system(size: 15))
                        }

                        if track.canDownload {
                            let saved = model.downloadedKeys.contains(track.key)
                            let saving = model.downloadingKeys.contains(track.key)
                            QuadGlassCircleButton(size: 42, disabled: saved || saving) {
                                Task { await model.downloadTrack(track) }
                            } label: {
                                Image(systemName: saved ? "checkmark" : "arrow.down")
                                    .font(.system(size: 15))
                                    .foregroundStyle(saved ? model.activeAccentColor : .white)
                            }
                        }

                        QuadGlassCircleButton(size: 42) {
                            model.copyTrackLink(track)
                        } label: {
                            Image(systemName: "square.and.arrow.up").font(.system(size: 15))
                        }
                    }
                }

                // Метаданные трека
                VStack(alignment: .leading, spacing: 6) {
                    if let album = track.album, !album.isEmpty { detailRow("Альбом", album) }
                    if let year = track.year { detailRow("Год", String(year)) }
                    if let genre = track.genre, !genre.isEmpty { detailRow("Жанр", IOSAppModel.genreDisplayName(genre)) }
                    if let label = track.label, !label.isEmpty { detailRow("Лейбл", label) }
                    detailRow("Сервис", track.providerName)
                }
                .padding(.horizontal, 28)
                .padding(.top, 4)
                .padding(.bottom, 34)
            }
        }
    }

    private func detailRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 13))
                .foregroundStyle(QuadPalette.muted)
                .frame(width: 76, alignment: .leading)
            Text(value)
                .font(.system(size: 13))
                .foregroundStyle(QuadPalette.text.opacity(0.85))
                .lineLimit(1)
            Spacer()
        }
    }

    // MARK: - Вкладка «Текст»

    private var activeLyricIndex: Int? {
        guard let lyrics = model.currentLyrics, lyrics.synced else { return nil }
        let now = model.player.currentTime + 0.15
        return lyrics.lines.lastIndex { ($0.time ?? .infinity) <= now }
    }

    @ViewBuilder
    private var lyricsTabView: some View {
        if model.isLoadingLyrics {
            Spacer()
            ProgressView("Загрузка текста...")
            Spacer()
        } else if let lyrics = model.currentLyrics, !lyrics.lines.isEmpty {
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 18) {
                        ForEach(Array(lyrics.lines.enumerated()), id: \.element.id) { idx, line in
                            let isActive = lyrics.synced && activeLyricIndex == idx
                            let dist = activeLyricIndex.map { abs(idx - $0) } ?? 0
                            let alpha = lyrics.synced ? max(0.18, 0.42 - Double(dist) * 0.05) : 0.84

                            Text(line.text)
                                .font(.system(size: isActive ? 27 : 21, weight: isActive ? .bold : .medium, design: .rounded))
                                .foregroundStyle(isActive ? Color.white : Color.white.opacity(alpha))
                                .shadow(color: isActive ? model.activeAccentColor.opacity(0.35) : .clear, radius: 12)
                                .animation(.easeOut(duration: 0.28), value: isActive)
                                .id(line.id)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    if let t = line.time { model.player.seek(to: t) }
                                }
                        }

                        if !lyrics.writers.isEmpty {
                            Text("Авторы: \(lyrics.writers.joined(separator: ", "))")
                                .font(.caption)
                                .foregroundStyle(QuadPalette.muted)
                                .padding(.top, 20)
                        }
                    }
                    .padding(.horizontal, 26)
                    .padding(.vertical, 60)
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
                    withAnimation(.easeInOut(duration: 0.42)) {
                        proxy.scrollTo(lyrics.lines[newIdx].id, anchor: .center)
                    }
                }
            }
        } else {
            Spacer()
            Text("Текста нет")
                .font(.system(size: 16, weight: .light))
                .foregroundStyle(QuadPalette.muted)
            Spacer()
        }
    }

    // MARK: - Вкладка «Очередь»

    private var queueTabView: some View {
        let upNext = model.upNext
        let upcoming = model.upcomingTracks

        return Group {
            if upNext.isEmpty && upcoming.isEmpty {
                Spacer()
                Text("Дальше ничего нет")
                    .foregroundStyle(QuadPalette.muted)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        if !upNext.isEmpty {
                            Text("Следующие")
                                .font(.system(size: 13))
                                .foregroundStyle(QuadPalette.muted)
                                .padding(.horizontal, 20)
                                .padding(.top, 8)
                            ForEach(Array(upNext.enumerated()), id: \.offset) { pos, track in
                                HStack(spacing: 12) {
                                    TrackArtworkView(url: track.cover, size: 44, cornerRadius: 8)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(track.title).font(.subheadline).foregroundStyle(.white).lineLimit(1)
                                        Text(track.artists).font(.caption).foregroundStyle(QuadPalette.muted).lineLimit(1)
                                    }
                                    Spacer()
                                    Button {
                                        model.removeUpNext(at: pos)
                                    } label: {
                                        Image(systemName: "xmark")
                                            .font(.caption)
                                            .foregroundStyle(QuadPalette.muted)
                                            .frame(width: 30, height: 30)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 20)
                                .padding(.vertical, 6)
                                .contentShape(Rectangle())
                                .onTapGesture { model.playUpNext(at: pos) }
                            }
                        }

                        if !upcoming.isEmpty {
                            Text("Дальше")
                                .font(.system(size: 13))
                                .foregroundStyle(QuadPalette.muted)
                                .padding(.horizontal, 20)
                                .padding(.top, 12)
                            ForEach(upcoming, id: \.index) { item in
                                HStack(spacing: 12) {
                                    TrackArtworkView(url: item.track.cover, size: 44, cornerRadius: 8)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.track.title).font(.subheadline).foregroundStyle(.white).lineLimit(1)
                                        Text(item.track.artists).font(.caption).foregroundStyle(QuadPalette.muted).lineLimit(1)
                                    }
                                    Spacer()
                                }
                                .padding(.horizontal, 20)
                                .padding(.vertical, 6)
                                .contentShape(Rectangle())
                                .onTapGesture { model.jumpToQueue(index: item.index) }
                            }
                        }
                    }
                    .padding(.bottom, 40)
                }
            }
        }
    }
}

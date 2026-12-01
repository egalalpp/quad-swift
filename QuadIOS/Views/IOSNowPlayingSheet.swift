import QuadCore
import SwiftUI
import UIKit

/// Полноэкранная карточка трека iOS 26 Liquid Glass:
/// - Свайп по обложке влево/вправо для переключения трека
/// - Текст песни открывается прямо на месте обложки с плавным переходом без переездов строк
/// - Информация о треке вынесена в отдельную кнопку «Инфо»
/// - Чистый прогресс-бар без надписи формата/битрейта
/// - Переработанные нативные Liquid Glass кнопки управления и нижняя стеклянная панель действий.
struct IOSNowPlayingSheet: View {
    @Environment(IOSAppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var showLyrics = false
    @State private var showInfoSheet = false
    @State private var showQueueSheet = false
    @State private var isScrubbing = false
    @State private var scrubFraction: Double = 0
    @State private var coverDragX: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let stageSize = min(w - 44, max(250, h * 0.42))

            ZStack {
                model.background.color.ignoresSafeArea()

                if let track = model.currentTrack {
                    IOSCoverAmbientGlow(
                        url: track.coverLarge ?? track.coverMedium,
                        opacity: max(0.26, model.glowIntensity * 1.15)
                    )
                }

                if let track = model.currentTrack {
                    VStack(spacing: 0) {
                        // Верхняя минималистичная панель
                        HStack {
                            QuadGlassCircleButton(size: 38) {
                                dismiss()
                            } label: {
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 14, weight: .semibold))
                            }

                            Spacer()

                            Capsule()
                                .fill(Color.white.opacity(0.24))
                                .frame(width: 38, height: 4)

                            Spacer()

                            AirPlayRoutePickerView(tintColor: .white)
                                .frame(width: 38, height: 38)
                                .glassEffect(.regular.interactive(), in: Circle())
                        }
                        .padding(.horizontal, 22)
                        .padding(.top, 14)

                        Spacer(minLength: 10)

                        // Центральная сцена: либо обложка (свайп влево/вправо), либо плавный текст песни на её месте
                        ZStack {
                            if showLyrics {
                                IOSNowPlayingLyricsStage(track: track)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: stageSize + 22)
                                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                            } else {
                                artworkStage(track: track, size: stageSize)
                                    .frame(height: stageSize + 22)
                                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                            }
                        }
                        .animation(.smooth(duration: 0.36), value: showLyrics)

                        Spacer(minLength: 12)

                        // Название, исполнитель и лайк
                        HStack(alignment: .center, spacing: 14) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(track.title)
                                    .font(.system(size: 21, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)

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
                                        .font(.system(size: 15, weight: .regular))
                                        .foregroundStyle(Color.white.opacity(0.64))
                                        .lineLimit(1)
                                }
                                .buttonStyle(.plain)
                            }

                            Spacer()

                            let liked = model.isLiked(track)
                            QuadGlassCircleButton(size: 42, active: liked, accent: model.activeAccentColor) {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                Task { await model.toggleLike(track) }
                            } label: {
                                Image(systemName: liked ? "heart.fill" : "heart")
                                    .font(.system(size: 17, weight: .medium))
                                    .symbolEffect(.bounce, value: liked)
                            }
                        }
                        .padding(.horizontal, 26)

                        // Чистый прогресс-бар без надписи формата/MP3
                        progressBar
                            .padding(.horizontal, 26)
                            .padding(.top, 18)

                        // Красивые кнопки управления плеером
                        transportControls
                            .padding(.top, 22)

                        // Нижняя цельная стеклянная панель действий (Текст / Волна / Инфо / Очередь / Ещё)
                        bottomActionDock(track: track)
                            .padding(.horizontal, 22)
                            .padding(.top, 24)
                            .padding(.bottom, max(20, geo.safeAreaInsets.bottom + 8))
                    }
                    .frame(width: w, height: h)
                }
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showInfoSheet) {
            if let track = model.currentTrack {
                IOSTrackInfoSheet(track: track)
                    .environment(model)
            }
        }
        .sheet(isPresented: $showQueueSheet) {
            IOSQueueSheet()
                .environment(model)
        }
    }

    // MARK: - Обложка со свайпом влево/вправо

    private func artworkStage(track: Track, size: CGFloat) -> some View {
        let radius = CGFloat(18.0 * model.roundness)
        let dragProgress = min(1.0, abs(coverDragX) / 260.0)

        return TrackArtworkView(
            url: track.coverLarge ?? track.coverMedium,
            size: size,
            cornerRadius: radius
        )
        .shadow(color: .black.opacity(0.55), radius: 32, y: 18)
        .scaleEffect((model.player.isPlaying ? 1.0 : 0.93) * (1.0 - dragProgress * 0.05))
        .offset(x: coverDragX)
        .rotationEffect(.degrees(Double(coverDragX / 36.0)))
        .opacity(1.0 - dragProgress * 0.35)
        .animation(.spring(response: 0.44, dampingFraction: 0.8), value: model.player.isPlaying)
        .id(track.key)
        .transition(.opacity.combined(with: .scale(scale: 0.96)))
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 14)
                .onChanged { val in
                    guard abs(val.translation.width) > abs(val.translation.height) * 0.8 else { return }
                    coverDragX = val.translation.width
                }
                .onEnded { val in
                    let dx = val.translation.width
                    let predicted = val.predictedEndTranslation.width
                    if dx < -64 || predicted < -130 {
                        if model.hasNextTrack {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            withAnimation(.easeOut(duration: 0.14)) { coverDragX = -260 }
                            model.nextTrack()
                            coverDragX = 0
                        } else {
                            withAnimation(.spring(response: 0.36, dampingFraction: 0.78)) { coverDragX = 0 }
                        }
                    } else if dx > 64 || predicted > 130 {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.easeOut(duration: 0.14)) { coverDragX = 260 }
                        model.previousTrack()
                        coverDragX = 0
                    } else {
                        withAnimation(.spring(response: 0.38, dampingFraction: 0.78)) {
                            coverDragX = 0
                        }
                    }
                }
        )
    }

    // MARK: - Прогресс-бар (только время слева и справа)

    private var progressBar: some View {
        VStack(spacing: 8) {
            GeometryReader { geo in
                let w = max(geo.size.width, 1)
                let frac = isScrubbing ? scrubFraction : model.player.progress
                let trackHeight: CGFloat = isScrubbing ? 7 : 4.5

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.18))
                        .frame(height: trackHeight)

                    Capsule()
                        .fill(model.activeAccentColor)
                        .frame(width: max(trackHeight, w * frac), height: trackHeight)
                }
                .frame(height: 24)
                .contentShape(Rectangle())
                .animation(.smooth(duration: 0.16), value: isScrubbing)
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
                Text(formatDuration(model.player.duration))
            }
            .font(.system(size: 12, weight: .medium).monospacedDigit())
            .foregroundStyle(Color.white.opacity(0.55))
        }
    }

    // MARK: - Основные кнопки плеера (выразительные и аккуратные)

    private var transportControls: some View {
        HStack(spacing: 42) {
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                model.previousTrack()
            } label: {
                Image(systemName: "backward.fill")
                    .font(.system(size: 28, weight: .medium))
                    .foregroundStyle(.white.opacity(0.94))
                    .frame(width: 52, height: 52)
                    .contentShape(Circle())
            }
            .buttonStyle(QuadTapScaleButtonStyle())

            Button {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                model.player.togglePlayPause()
            } label: {
                ZStack {
                    if model.player.isBuffering {
                        ProgressView()
                            .tint(.white)
                            .controlSize(.regular)
                    } else {
                        Image(systemName: model.player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 30, weight: .semibold))
                            .foregroundStyle(.white)
                            .contentTransition(.symbolEffect(.replace))
                            .offset(x: model.player.isPlaying ? 0 : 2)
                    }
                }
                .frame(width: 74, height: 74)
                .glassEffect(.regular.interactive(), in: Circle())
                .shadow(color: model.activeAccentColor.opacity(0.18), radius: 22, y: 6)
            }
            .buttonStyle(QuadTapScaleButtonStyle())

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                model.nextTrack()
            } label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: 28, weight: .medium))
                    .foregroundStyle(model.hasNextTrack ? .white.opacity(0.94) : Color.white.opacity(0.32))
                    .frame(width: 52, height: 52)
                    .contentShape(Circle())
            }
            .buttonStyle(QuadTapScaleButtonStyle())
            .disabled(!model.hasNextTrack)
        }
    }

    // MARK: - Нижняя стеклянная панель действий

    private func bottomActionDock(track: Track) -> some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 0) {
                dockButton(
                    icon: showLyrics ? "quote.bubble.fill" : "quote.bubble",
                    active: showLyrics
                ) {
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                    withAnimation(.smooth(duration: 0.34)) {
                        showLyrics.toggle()
                    }
                }

                dockButton(
                    icon: "waveform",
                    active: model.isWaveActive
                ) {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    Task { await model.startWave(from: track) }
                }

                dockButton(
                    icon: "info.circle",
                    active: showInfoSheet
                ) {
                    showInfoSheet = true
                }

                dockButton(
                    icon: "list.bullet",
                    active: showQueueSheet
                ) {
                    showQueueSheet = true
                }

                Menu {
                    Button("Добавить в плейлист", systemImage: "plus") {
                        model.playlistSheetTrack = track
                    }
                    if track.canDownload {
                        let saved = model.downloadedKeys.contains(track.key)
                        let saving = model.downloadingKeys.contains(track.key)
                        Button(
                            saved ? "Сохранено в Файлы" : (saving ? "Скачивается..." : "Скачать MP3"),
                            systemImage: saved ? "checkmark.circle.fill" : "arrow.down.circle"
                        ) {
                            Task { await model.downloadTrack(track) }
                        }
                        .disabled(saved || saving)
                    }
                    Button("Скопировать ссылку", systemImage: "square.and.arrow.up") {
                        model.copyTrackLink(track)
                    }
                    Divider()
                    Button("Не нравится", systemImage: "nosign", role: .destructive) {
                        Task { await model.dislikeTrack(track) }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(.white.opacity(0.86))
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .contentShape(Rectangle())
                }
            }
            .padding(.horizontal, 6)
            .glassEffect(.regular, in: Capsule())
        }
    }

    private func dockButton(icon: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: active ? .semibold : .medium))
                .foregroundStyle(active ? model.activeAccentColor : .white.opacity(0.86))
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .background(
                    Capsule()
                        .fill(active ? model.activeAccentColor.opacity(0.16) : Color.clear)
                        .padding(.vertical, 4)
                        .padding(.horizontal, 2)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(QuadTapScaleButtonStyle())
    }
}

private struct QuadTapScaleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.88 : 1.0)
            .opacity(configuration.isPressed ? 0.78 : 1.0)
            .animation(.spring(response: 0.24, dampingFraction: 0.72), value: configuration.isPressed)
    }
}

// MARK: - Плавный синхронизированный текст на месте обложки (без переезда строк!)

private struct IOSNowPlayingLyricsStage: View {
    let track: Track
    @Environment(IOSAppModel.self) private var model

    private var activeIndex: Int? {
        guard let lyrics = model.currentLyrics, lyrics.synced else { return nil }
        let now = model.player.currentTime + 0.12
        return lyrics.lines.lastIndex { ($0.time ?? .infinity) <= now }
    }

    var body: some View {
        Group {
            if model.isLoadingLyrics {
                VStack(spacing: 12) {
                    ProgressView().tint(.white)
                    Text("Загрузка текста...")
                        .font(.system(size: 14))
                        .foregroundStyle(Color.white.opacity(0.55))
                }
            } else if let lyrics = model.currentLyrics, !lyrics.lines.isEmpty {
                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        // Используем обычный VStack (не LazyVStack), чтобы прокрутка и высоты не дергались
                        VStack(alignment: .leading, spacing: 18) {
                            Spacer(minLength: 72)

                            ForEach(Array(lyrics.lines.enumerated()), id: \.element.id) { idx, line in
                                let isActive = lyrics.synced && activeIndex == idx
                                let isPast = lyrics.synced && (activeIndex.map { idx < $0 } ?? false)
                                let dist = activeIndex.map { abs(idx - $0) } ?? 0
                                let targetOpacity: Double = lyrics.synced
                                    ? (isActive ? 1.0 : (isPast ? 0.28 : max(0.24, 0.48 - Double(dist) * 0.05)))
                                    : 0.86

                                // Фиксированный размер и вес шрифта — слова НИКОГДА не прыгают на новую строку!
                                Text(line.text)
                                    .font(.system(size: 22, weight: .bold, design: .rounded))
                                    .lineSpacing(4)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .foregroundStyle(Color.white.opacity(targetOpacity))
                                    .scaleEffect(lyrics.synced ? (isActive ? 1.0 : 0.94) : 1.0, anchor: .leading)
                                    .blur(radius: lyrics.synced ? (isActive ? 0 : (dist <= 1 ? 0.35 : 0.85)) : 0)
                                    .shadow(
                                        color: isActive ? model.activeAccentColor.opacity(0.28) : .clear,
                                        radius: 12
                                    )
                                    .animation(.easeInOut(duration: 0.45), value: activeIndex)
                                    .id(line.id)
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        if let t = line.time {
                                            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                                            model.player.seek(to: t)
                                        }
                                    }
                            }

                            if !lyrics.writers.isEmpty {
                                Text("Авторы: \(lyrics.writers.joined(separator: ", "))")
                                    .font(.caption)
                                    .foregroundStyle(Color.white.opacity(0.42))
                                    .padding(.top, 14)
                            }

                            Spacer(minLength: 88)
                        }
                        .padding(.horizontal, 26)
                    }
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: .black, location: 0.14),
                                .init(color: .black, location: 0.84),
                                .init(color: .clear, location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .onAppear {
                        if let idx = activeIndex, lyrics.lines.indices.contains(idx) {
                            proxy.scrollTo(lyrics.lines[idx].id, anchor: .center)
                        }
                    }
                    .onChange(of: activeIndex) { _, newIdx in
                        guard let newIdx, lyrics.lines.indices.contains(newIdx) else { return }
                        withAnimation(.spring(response: 0.62, dampingFraction: 0.88)) {
                            proxy.scrollTo(lyrics.lines[newIdx].id, anchor: .center)
                        }
                    }
                }
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "quote.bubble")
                        .font(.system(size: 32, weight: .light))
                        .foregroundStyle(Color.white.opacity(0.32))
                    Text("Текста нет")
                        .font(.system(size: 16, weight: .regular))
                        .foregroundStyle(Color.white.opacity(0.55))
                }
            }
        }
    }
}

// MARK: - Шторка «Инфо о треке» (вынесена в отдельную кнопку)

private struct IOSTrackInfoSheet: View {
    let track: Track
    @Environment(IOSAppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(spacing: 14) {
                        TrackArtworkView(
                            url: track.coverMedium ?? track.cover,
                            size: 64,
                            cornerRadius: CGFloat(12.0 * model.roundness)
                        )
                        VStack(alignment: .leading, spacing: 3) {
                            Text(track.title)
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(2)
                            Text(track.artists)
                                .font(.system(size: 14))
                                .foregroundStyle(QuadPalette.muted)
                                .lineLimit(1)
                        }
                        Spacer()
                    }

                    VStack(spacing: 12) {
                        if let album = track.album, !album.isEmpty { infoRow("Альбом", album) }
                        if let year = track.year { infoRow("Год", String(year)) }
                        if let genre = track.genre, !genre.isEmpty {
                            infoRow("Жанр", IOSAppModel.genreDisplayName(genre))
                        }
                        if let label = track.label, !label.isEmpty { infoRow("Лейбл", label) }
                        infoRow("Длительность", formatDuration(max(model.player.duration, track.durationSeconds)))
                        infoRow("Сервис", track.providerName)
                        if !model.player.streamQuality.isEmpty {
                            infoRow("Поток", model.player.streamQuality)
                        }
                    }
                    .padding(16)
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                    QuadGlassPillButton(accent: model.activeAccentColor, height: 44, horizontalPadding: 18) {
                        model.copyTrackLink(track)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "link")
                            Text("Скопировать ссылку")
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(20)
            }
            .background(Color.black)
            .navigationTitle("О треке")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
        .preferredColorScheme(.dark)
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(title)
                .font(.system(size: 14))
                .foregroundStyle(QuadPalette.muted)
                .frame(width: 112, alignment: .leading)
            Text(value)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.white)
                .multilineTextAlignment(.leading)
            Spacer()
        }
    }
}

// MARK: - Шторка «Очередь»

private struct IOSQueueSheet: View {
    @Environment(IOSAppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let upNext = model.upNext
        let upcoming = model.upcomingTracks

        NavigationStack {
            Group {
                if upNext.isEmpty && upcoming.isEmpty {
                    VStack {
                        Spacer()
                        Text("Дальше ничего нет")
                            .foregroundStyle(QuadPalette.muted)
                        Spacer()
                    }
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 4) {
                            if !upNext.isEmpty {
                                Text("Следующие")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(QuadPalette.muted)
                                    .padding(.horizontal, 20)
                                    .padding(.top, 8)
                                ForEach(Array(upNext.enumerated()), id: \.offset) { pos, track in
                                    HStack(spacing: 12) {
                                        TrackArtworkView(url: track.cover, size: 46, cornerRadius: 8)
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
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(QuadPalette.muted)
                                    .padding(.horizontal, 20)
                                    .padding(.top, 12)
                                ForEach(upcoming, id: \.index) { item in
                                    HStack(spacing: 12) {
                                        TrackArtworkView(url: item.track.cover, size: 46, cornerRadius: 8)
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
                        .padding(.bottom, 32)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black)
            .navigationTitle("Очередь")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .preferredColorScheme(.dark)
    }
}

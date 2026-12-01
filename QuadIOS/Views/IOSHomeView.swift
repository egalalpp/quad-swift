import QuadCore
import SwiftUI

/// Главная страница Quad для iPhone:
/// - Интерактивные свайпаемые линии обложек с кэшированием (обложки не пропадают!)
/// - «Моя волна» встроена прямо в «Миксануть» + кнопка настроек волны справа.
struct IOSHomeView: View {
    @Environment(IOSAppModel.self) private var model

    private var activeWaveTuneCount: Int {
        var count = 0
        if model.waveMode != .mix { count += 1 }
        if model.waveSource != nil { count += 1 }
        if model.waveFilters.era != nil { count += 1 }
        if model.waveFilters.genre != nil { count += 1 }
        if model.waveSeed != nil { count += 1 }
        return count
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let tileSize = min(158, max(122, h * 0.185))
            let gap: CGFloat = 12

            ZStack {
                model.background.color

                // Интерактивная стена обложек: каждую линию можно листать свайпами влево/вправо и тапать по трекам!
                if !model.homeWallTracks.isEmpty {
                    VStack(spacing: gap) {
                        ForEach(0..<5, id: \.self) { rowIdx in
                            HomeCoverStripRow(
                                tracks: tracksForRow(rowIdx),
                                tileSize: tileSize,
                                gap: gap,
                                cornerRadius: CGFloat(14.0 * model.roundness),
                                driftSpeed: (rowIdx % 2 == 0) ? 10.0 : -8.5,
                                onSelect: { track in
                                    if let fullIdx = model.homeWallTracks.firstIndex(where: { $0.key == track.key }) {
                                        model.play(tracks: model.homeWallTracks, startingAt: fullIdx)
                                    } else {
                                        model.play(tracks: [track], startingAt: 0)
                                    }
                                }
                            )
                        }
                    }
                    .frame(width: w + 120)
                    .rotationEffect(.degrees(-5))
                    .frame(width: w, height: h)
                    .clipped()
                }

                // Мягкая виньетка (не перехватывает касания, чтобы линии свободно свайпались!)
                ZStack {
                    RadialGradient(
                        colors: [Color.black.opacity(0.78), Color.black.opacity(0.32), Color.black.opacity(0.72)],
                        center: .center,
                        startRadius: 24,
                        endRadius: max(w, h) * 0.62
                    )

                    LinearGradient(
                        colors: [model.background.color.opacity(0.86), .clear],
                        startPoint: .top,
                        endPoint: UnitPoint(x: 0.5, y: 0.20)
                    )

                    LinearGradient(
                        colors: [model.background.color, .clear],
                        startPoint: .bottom,
                        endPoint: UnitPoint(x: 0.5, y: 0.72)
                    )
                }
                .frame(width: w, height: h)
                .allowsHitTesting(false)

                // Центр: приветствие, статистика, Медиатека и Миксануть (Моя волна) + Настройки волны
                VStack(spacing: 0) {
                    Text(heroTitle)
                        .font(.system(size: 36, weight: .light))
                        .tracking(-0.8)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .allowsHitTesting(false)

                    if !statsLine.isEmpty {
                        Text(statsLine)
                            .font(.system(size: 14))
                            .foregroundStyle(Color.white.opacity(0.65))
                            .multilineTextAlignment(.center)
                            .padding(.top, 10)
                            .allowsHitTesting(false)
                    }

                    GlassEffectContainer(spacing: 12) {
                        VStack(spacing: 12) {
                            if model.connectedCount > 0 {
                                QuadPrimaryPillButton(accent: model.activeAccentColor, height: 48, horizontalPadding: 30) {
                                    model.selectedTab = .library
                                } label: {
                                    Text("Медиатека")
                                }

                                // «Миксануть» со встроенной Моей волной + кнопка настроек волны справа
                                HStack(spacing: 10) {
                                    QuadGlassPillButton(
                                        active: model.isWaveActive,
                                        accent: model.activeAccentColor,
                                        height: 48,
                                        horizontalPadding: 24,
                                        disabled: model.isLoadingWave
                                    ) {
                                        Task { await model.startWave() }
                                    } label: {
                                        HStack(spacing: 9) {
                                            if model.isLoadingWave {
                                                ProgressView()
                                                    .tint(model.isWaveActive ? model.activeAccentColor : .white)
                                                    .controlSize(.small)
                                            } else if model.isWaveActive {
                                                PlayingBarsView(isPlaying: model.player.isPlaying, color: model.activeAccentColor)
                                            } else {
                                                Image(systemName: "waveform")
                                                    .font(.system(size: 15, weight: .semibold))
                                            }
                                            Text("Миксануть")
                                        }
                                    }

                                    QuadGlassCircleButton(
                                        size: 48,
                                        active: activeWaveTuneCount > 0,
                                        accent: model.activeAccentColor
                                    ) {
                                        model.showWaveSettingsSheet = true
                                    } label: {
                                        ZStack(alignment: .topTrailing) {
                                            Image(systemName: "slider.horizontal.3")
                                                .font(.system(size: 16, weight: .medium))
                                            if activeWaveTuneCount > 0 {
                                                Circle()
                                                    .fill(model.activeAccentColor)
                                                    .frame(width: 7, height: 7)
                                                    .offset(x: 6, y: -5)
                                            }
                                        }
                                    }
                                    .accessibilityLabel("Настройки волны")
                                }
                            } else {
                                QuadPrimaryPillButton(accent: model.activeAccentColor, height: 48, horizontalPadding: 28) {
                                    model.selectedTab = .settings
                                } label: {
                                    Text("Подключить аккаунт")
                                }
                            }
                        }
                    }
                    .padding(.top, 26)
                }
                .padding(.horizontal, 28)
                .position(x: w / 2, y: h * 0.46)
            }
            .frame(width: w, height: h)
            .clipped()
        }
        .ignoresSafeArea()
    }

    private func tracksForRow(_ row: Int) -> [Track] {
        let all = model.homeWallTracks
        guard !all.isEmpty else { return [] }
        let chunk = max(8, min(14, all.count))
        var result: [Track] = []
        result.reserveCapacity(chunk)
        for i in 0..<chunk {
            result.append(all[(row * 7 + i) % all.count])
        }
        return result
    }

    private var heroTitle: String {
        guard model.connectedCount > 0 else { return "Вся музыка\nв одном месте" }
        let hour = Calendar.current.component(.hour, from: Date())
        let greet: String
        if hour < 5 { greet = "Доброй ночи" }
        else if hour < 12 { greet = "Доброе утро" }
        else if hour < 18 { greet = "Добрый день" }
        else { greet = "Добрый вечер" }
        if let name = model.primaryAccount?.account, !name.isEmpty {
            return "\(greet),\n\(name)"
        }
        return greet
    }

    private var statsLine: String {
        guard model.connectedCount > 0 else { return "" }
        let liked = model.libraryCollections.filter { $0.group == .liked }.reduce(0) { $0 + $1.count }
        let albums = model.libraryCollections.filter { $0.group == .albums }.count
        let playlists = model.libraryCollections.filter { $0.group == .playlists || $0.group == .collections }.count
        var parts: [String] = []
        if liked > 0 { parts.append("\(liked) \(IOSAppModel.plural(liked, "трек", "трека", "треков"))") }
        if albums > 0 { parts.append("\(albums) \(IOSAppModel.plural(albums, "альбом", "альбома", "альбомов"))") }
        if playlists > 0 { parts.append("\(playlists) \(IOSAppModel.plural(playlists, "плейлист", "плейлиста", "плейлистов"))") }
        return parts.joined(separator: " · ")
    }
}

/// Отдельная интерактивная строка обложек:
/// - Нативный горизонтальный ScrollView с плавным инерционным свайпом пальцем
/// - Обложки загружаются через QuadImageCache и остаются в памяти без моргания и чёрных квадратов.
private struct HomeCoverStripRow: View {
    let tracks: [Track]
    let tileSize: CGFloat
    let gap: CGFloat
    let cornerRadius: CGFloat
    let driftSpeed: CGFloat
    let onSelect: (Track) -> Void

    @State private var rawOffset: CGFloat = 0
    @State private var dragDelta: CGFloat = 0
    @State private var isDragging = false

    private var cycleWidth: CGFloat {
        max((tileSize + gap) * CGFloat(max(tracks.count, 1)), 1)
    }

    private func wrappedOffset(_ value: CGFloat) -> CGFloat {
        let cycle = cycleWidth
        var wrapped = value.truncatingRemainder(dividingBy: cycle)
        if wrapped > 0 { wrapped -= cycle }
        return wrapped
    }

    var body: some View {
        let totalOffset = wrappedOffset(rawOffset + dragDelta)

        HStack(spacing: gap) {
            ForEach(0..<3, id: \.self) { copy in
                ForEach(Array(tracks.enumerated()), id: \.offset) { idx, track in
                    TrackArtworkView(
                        url: track.coverMedium ?? track.cover,
                        size: tileSize,
                        cornerRadius: cornerRadius
                    )
                    .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                    .onTapGesture {
                        onSelect(track)
                    }
                    .id("\(copy)-\(idx)-\(track.key)")
                }
            }
        }
        .offset(x: totalOffset)
        .frame(height: tileSize)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 8)
                .onChanged { value in
                    isDragging = true
                    dragDelta = value.translation.width
                }
                .onEnded { value in
                    let predictedExtra = (value.predictedEndTranslation.width - value.translation.width) * 0.42
                    let committed = value.translation.width + predictedExtra
                    dragDelta = 0
                    withAnimation(.interpolatingSpring(stiffness: 110, damping: 23)) {
                        rawOffset += committed
                    }
                    isDragging = false
                }
        )
        .task(id: tracks.count) {
            // Лёгкий плавный дрейф без пересоздания View; обёртка rawOffset только при большом сдвиге (без скачков)
            let stepPerTick = driftSpeed / 30.0
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 33_333_333)
                if !isDragging {
                    rawOffset -= stepPerTick
                    let limit = cycleWidth * 10
                    if abs(rawOffset) > limit {
                        rawOffset = wrappedOffset(rawOffset)
                    }
                }
            }
        }
    }
}

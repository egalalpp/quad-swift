import QuadCore
import SwiftUI

/// Экран «Моя волна» 1 в 1 (wave.js + wave-view.js + strings-scene.js) с настоящим Liquid Glass.
struct WaveView: View {
    @Environment(AppModel.self) private var model
    @State private var showTune = false
    @Namespace private var waveNS

    private var activeTuneCount: Int {
        [model.waveFilters.genre != nil, model.waveFilters.era != nil, model.waveSeed != nil].filter { $0 }.count
    }

    var body: some View {
        @Bindable var bindableModel = model

        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let edge: CGFloat = 88
            let freeH = h - edge - 40
            let half = round(min(w * 0.36, freeH * 0.72, 380) / 2)
            let centerX = w / 2
            let centerY = 40 + freeH / 2
            let coverSize = max(120, round(half * 0.96))

            ZStack {
                model.background.color

                StringsQuadCanvas(
                    accent: model.activeAccentColor,
                    isPlaying: model.player.isPlaying,
                    waveFX: model.waveFX,
                    center: CGPoint(x: centerX, y: centerY),
                    half: half
                )
                .frame(width: w, height: h)
                .allowsHitTesting(false)

                VStack {
                    Text("Моя волна")
                        .font(.system(size: 14, weight: .regular))
                        .foregroundStyle(Color.white.opacity(0.45))
                        .padding(.top, 30)
                    Spacer()
                }
                .allowsHitTesting(false)

                // Центр внутри вращающихся струн
                Group {
                    if model.isWaveActive, let track = model.currentTrack {
                        VStack(spacing: 9) {
                            TrackArtworkView(
                                url: track.coverLarge ?? track.coverMedium,
                                size: coverSize,
                                cornerRadius: CGFloat(12.0 * model.roundness)
                            )
                            .shadow(color: .black.opacity(0.6), radius: 24, y: 10)
                            .onTapGesture {
                                withAnimation(.easeOut(duration: 0.28)) {
                                    model.showTrackPage = true
                                }
                            }

                            Text(track.title)
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .frame(maxWidth: half * 1.5)

                            ArtistLinksRow(track: track, fontSize: 13)
                                .frame(maxWidth: half * 1.5)

                            if let why = track.why, !why.isEmpty {
                                Text(why)
                                    .font(.system(size: 12))
                                    .foregroundStyle(Color.white.opacity(0.42))
                                    .lineLimit(1)
                            }
                        }
                    } else {
                        QuadPrimaryPillButton(accent: model.activeAccentColor, disabled: model.isLoadingWave) {
                            Task { await model.startWave() }
                        } label: {
                            if model.isLoadingWave {
                                ProgressView().controlSize(.small)
                            } else {
                                Text("Запустить волну")
                            }
                        }
                    }
                }
                .position(x: centerX, y: centerY)

                // Панель тонкой настройки (.wave-tune)
                if showTune {
                    VStack(alignment: .leading, spacing: 10) {
                        if !model.waveGenres.isEmpty {
                            tuneRow(label: "Жанр") {
                                tuneChip(title: "Любой", active: model.waveFilters.genre == nil) {
                                    model.waveFilters.genre = nil
                                    model.waveSeed = nil
                                    Task { await model.applyWaveChanges() }
                                }
                                ForEach(model.waveGenres, id: \.self) { genre in
                                    tuneChip(title: AppModel.genreDisplayName(genre), active: model.waveFilters.genre == genre) {
                                        model.waveFilters.genre = (model.waveFilters.genre == genre) ? nil : genre
                                        model.waveSeed = nil
                                        Task { await model.applyWaveChanges() }
                                    }
                                }
                            }
                        }

                        tuneRow(label: "Эпоха") {
                            tuneChip(title: "Любая", active: model.waveFilters.era == nil) {
                                model.waveFilters.era = nil
                                model.waveSeed = nil
                                Task { await model.applyWaveChanges() }
                            }
                            ForEach(WaveEra.allCases) { era in
                                tuneChip(title: era.title, active: model.waveFilters.era == era) {
                                    model.waveFilters.era = (model.waveFilters.era == era) ? nil : era
                                    model.waveSeed = nil
                                    Task { await model.applyWaveChanges() }
                                }
                            }
                        }

                        tuneRow(label: "Старт") {
                            let label = model.waveSeed.map { "От «\($0.title)»" } ?? "От этого трека"
                            tuneChip(
                                title: label,
                                active: model.waveSeed != nil,
                                disabled: model.currentTrack == nil && model.waveSeed == nil
                            ) {
                                if model.waveSeed != nil {
                                    model.waveSeed = nil
                                    Task { await model.applyWaveChanges() }
                                } else if let cur = model.currentTrack {
                                    Task { await model.startWave(from: cur) }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .frame(maxWidth: min(560, w - 48))
                    .background(Color(white: 0.06, opacity: 0.86), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75)
                    )
                    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .shadow(color: .black.opacity(0.65), radius: 28, y: 12)
                    .position(x: centerX, y: h - edge - 156)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                }

                // Нижние контролы волны: переключатель сервисов + режимы в Liquid Glass
                VStack(spacing: 10) {
                    Spacer()

                    SourceSwitcherView(selection: $bindableModel.waveSource, allLabel: "Вперемешку") {
                        model.waveFilters.genre = nil
                        model.waveSeed = nil
                        Task {
                            let connected = await model.connectedProviders()
                            model.waveGenres = await model.waveService.topGenres(connected: connected, source: model.waveSource)
                            await model.applyWaveChanges()
                        }
                    }

                    GlassEffectContainer(spacing: 8) {
                        HStack(spacing: 6) {
                            ForEach(WaveMode.allCases) { mode in
                                QuadGlassPillButton(
                                    active: model.waveMode == mode,
                                    accent: model.activeAccentColor,
                                    height: 30,
                                    horizontalPadding: 13
                                ) {
                                    let changed = model.waveMode != mode
                                    withAnimation(.snappy) { model.waveMode = mode }
                                    if model.isWaveActive {
                                        if changed { Task { await model.applyWaveChanges() } }
                                    } else {
                                        Task { await model.startWave() }
                                    }
                                } label: {
                                    Text(mode.title)
                                }
                                .glassEffectID("wm-\(mode.rawValue)", in: waveNS)
                            }

                            Rectangle()
                                .fill(QuadPalette.line)
                                .frame(width: 1, height: 14)
                                .padding(.horizontal, 4)

                            QuadGlassPillButton(
                                active: showTune || activeTuneCount > 0,
                                accent: model.activeAccentColor,
                                height: 30,
                                horizontalPadding: 13
                            ) {
                                withAnimation(.snappy) { showTune.toggle() }
                            } label: {
                                Text(activeTuneCount > 0 ? "Настроить · \(activeTuneCount)" : "Настроить")
                            }
                            .glassEffectID("wtune", in: waveNS)

                            Rectangle()
                                .fill(QuadPalette.line)
                                .frame(width: 1, height: 14)
                                .padding(.horizontal, 4)

                            QuadGlassPillButton(
                                active: model.waveFX != .off,
                                accent: model.activeAccentColor,
                                height: 30,
                                horizontalPadding: 13
                            ) {
                                withAnimation(.snappy) {
                                    model.waveFX = (model.waveFX == .off) ? model.lastWaveFX : .off
                                }
                            } label: {
                                Text("Фон")
                            }
                            .glassEffectID("wfx", in: waveNS)
                        }
                    }
                    .padding(.bottom, edge + 18)
                }
                .frame(width: w, height: h)
            }
            .frame(width: w, height: h)
            .clipped()
        }
    }

    private func tuneRow<Content: View>(label: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .center, spacing: 10) {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(QuadPalette.muted)
                .frame(width: 56, alignment: .leading)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    content()
                }
            }
        }
    }

    private func tuneChip(title: String, active: Bool, disabled: Bool = false, action: @escaping () -> Void) -> some View {
        QuadGlassPillButton(
            active: active,
            accent: model.activeAccentColor,
            height: 28,
            horizontalPadding: 12,
            disabled: disabled,
            action: action
        ) {
            Text(title)
        }
    }
}

/// 4 вращающиеся вибрирующие струны и звёздная пыль (порт StringsScene из strings-scene.js).
private struct StringsQuadCanvas: View {
    let accent: Color
    let isPlaying: Bool
    let waveFX: QuadWaveFX
    let center: CGPoint
    let half: CGFloat

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, _ in
                let angle = t * 0.22
                let openCorners: CGFloat = 0.74
                let len = half * openCorners
                let c = CGFloat(cos(angle))
                let s = CGFloat(sin(angle))

                func turn(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                    CGPoint(x: center.x + x * c - y * s, y: center.y + x * s + y * c)
                }

                let fxScale: Double = waveFX == .full ? 1.0 : (waveFX == .soft ? 0.45 : 0.0)
                if fxScale > 0 {
                    let pulse = isPlaying ? (1.0 + 0.07 * fxScale * sin(t * 4.2)) : 1.0
                    let glowRadius = half * 2.1 * CGFloat(pulse)
                    let rect = CGRect(x: center.x - glowRadius / 2, y: center.y - glowRadius / 2, width: glowRadius, height: glowRadius)
                    context.fill(
                        Path(ellipseIn: rect),
                        with: .radialGradient(
                            Gradient(colors: [
                                accent.opacity((isPlaying ? 0.16 : 0.07) * fxScale),
                                accent.opacity(0.03 * fxScale),
                                .clear
                            ]),
                            center: center,
                            startRadius: half * 0.4,
                            endRadius: glowRadius * 0.5
                        )
                    )

                    let dustCount = isPlaying ? Int(90 * fxScale) : Int(44 * fxScale)
                    for i in 0..<dustCount {
                        let seed = Double(i) * 1.6180339887
                        let orbit = half * (1.08 + CGFloat((i % 19)) * 0.09)
                        let theta = seed * 6.283 + t * (0.04 + Double(i % 7) * 0.012) * (i % 2 == 0 ? 1 : -1)
                        let px = center.x + cos(theta) * orbit
                        let py = center.y + sin(theta) * orbit * 0.92
                        let r = CGFloat(0.7 + Double(i % 3) * 0.45)
                        let alpha = (isPlaying ? 0.45 : 0.22) * fxScale * (0.5 + 0.5 * sin(t * 2.1 + seed * 4))
                        context.fill(
                            Path(ellipseIn: CGRect(x: px - r, y: py - r, width: r * 2, height: r * 2)),
                            with: .color(accent.opacity(alpha))
                        )
                    }
                }

                let sides: [(CGPoint, CGPoint, Double, Double)] = [
                    (turn(-len, -half), turn(len, -half), 1.5, 4.0),
                    (turn(half, -len), turn(half, len), 2.5, 6.0),
                    (turn(len, half), turn(-len, half), 4.0, 9.0),
                    (turn(-half, len), turn(-half, -len), 6.0, 12.0)
                ]

                let pointsCount = 48
                let twoPi: Double = 2.0 * Double.pi
                for (sideIdx, side) in sides.enumerated() {
                    let (a, b, ripples, speed) = side
                    let dx = b.x - a.x
                    let dy = b.y - a.y
                    let sideLen = max(hypot(dx, dy), 1)
                    let nx = -dy / sideLen
                    let ny = dx / sideLen
                    let amp: CGFloat = isPlaying ? CGFloat(4.0 + 8.0 * fxScale) : 1.6

                    var path = Path()
                    let phaseBase: Double = t * speed
                    let sideOffset: Double = Double(sideIdx) * 1.4
                    for i in 0...pointsCount {
                        let u: Double = Double(i) / Double(pointsCount)
                        let envelope: Double = sin(Double.pi * u)
                        let arg1: Double = twoPi * ripples * u + phaseBase + sideOffset
                        let arg2: Double = twoPi * (ripples * 1.7) * u - phaseBase * 0.7
                        let wave: Double = sin(arg1)
                        let harmonic: Double = 0.45 * sin(arg2)
                        let disp: CGFloat = CGFloat((wave + harmonic) * envelope) * amp
                        let ux: CGFloat = CGFloat(u)
                        let pt = CGPoint(x: a.x + dx * ux + nx * disp, y: a.y + dy * ux + ny * disp)
                        if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
                    }

                    if isPlaying && fxScale > 0 {
                        context.stroke(
                            path,
                            with: .color(accent.opacity(0.18 * fxScale)),
                            style: StrokeStyle(lineWidth: 4, lineCap: .round)
                        )
                    }

                    context.stroke(
                        path,
                        with: .linearGradient(
                            Gradient(stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: accent.opacity(0.85), location: 0.16),
                                .init(color: accent.opacity(0.85), location: 0.84),
                                .init(color: .clear, location: 1.0)
                            ]),
                            startPoint: a,
                            endPoint: b
                        ),
                        style: StrokeStyle(lineWidth: 1.2, lineCap: .round)
                    )
                }
            }
        }
    }
}

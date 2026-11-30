import QuadCore
import SwiftUI

/// Главная страница 1 в 1 (home.css + home.js) — строго в границах окна, с идеальным центром и Liquid Glass.
struct HomeView: View {
    @Environment(AppModel.self) private var model

    @State private var mouseLocation: CGPoint? = nil
    @State private var hoveredCaption: String? = nil

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let tileSize = min(280, max(150, h * 0.27))
            let gap: CGFloat = 14
            let lightPoint = mouseLocation ?? CGPoint(x: w * 0.5, y: h * 0.45)
            let shiftX = mouseLocation.map { (0.5 - $0.x / max(w, 1)) * 26 } ?? 0
            let shiftY = mouseLocation.map { (0.5 - $0.y / max(h, 1)) * 26 } ?? 0

            ZStack {
                model.background.color

                // 1. Бегущая стена обложек: строго внутри Color.clear.overlay, поэтому НИКОГДА не сдвигает центр окна!
                Color.clear
                    .overlay {
                        if !model.homeWallTracks.isEmpty {
                            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                                let t = timeline.date.timeIntervalSinceReferenceDate
                                VStack(spacing: gap) {
                                    ForEach(0..<4, id: \.self) { rowIdx in
                                        let rowTracks = tracksForRow(rowIdx)
                                        let dir: CGFloat = (rowIdx % 2 == 0) ? 1 : -0.8
                                        let step = tileSize + gap
                                        let cycle = max(step * CGFloat(max(rowTracks.count, 1)), 1)
                                        let rawOffset = CGFloat(t * 20.0) * dir
                                        let wrapped = rawOffset.truncatingRemainder(dividingBy: cycle)
                                        let baseOffset = wrapped < 0 ? wrapped + cycle : wrapped

                                        HStack(spacing: gap) {
                                            ForEach(0..<2, id: \.self) { copy in
                                                ForEach(Array(rowTracks.enumerated()), id: \.offset) { idx, track in
                                                    CoverWallTile(
                                                        track: track,
                                                        size: tileSize,
                                                        roundness: model.roundness,
                                                        onHover: { inside in
                                                            withAnimation(.easeOut(duration: 0.16)) {
                                                                hoveredCaption = inside ? "\(track.title) — \(track.artists)" : nil
                                                            }
                                                        },
                                                        onTap: {
                                                            if let fullIdx = model.homeWallTracks.firstIndex(where: { $0.key == track.key }) {
                                                                model.play(tracks: model.homeWallTracks, startingAt: fullIdx)
                                                            }
                                                        }
                                                    )
                                                    .id("\(rowIdx)-\(copy)-\(idx)")
                                                }
                                            }
                                        }
                                        .offset(x: -baseOffset)
                                    }
                                }
                                .rotationEffect(.degrees(-6))
                                .offset(x: shiftX, y: shiftY)
                            }
                        }
                    }
                    .frame(width: w, height: h)
                    .clipped()

                // 2. Затемнение и прожектор за курсором (.home-shade)
                ZStack {
                    RadialGradient(
                        stops: [
                            .init(color: Color.black.opacity(0.05), location: 0.0),
                            .init(color: Color.black.opacity(0.45), location: 0.45),
                            .init(color: Color.black.opacity(0.88), location: 1.0)
                        ],
                        center: UnitPoint(
                            x: lightPoint.x / max(w, 1),
                            y: lightPoint.y / max(h, 1)
                        ),
                        startRadius: 20,
                        endRadius: 430
                    )

                    RadialGradient(
                        colors: [Color.black.opacity(0.86), .clear],
                        center: .center,
                        startRadius: 10,
                        endRadius: min(w, h) * 0.44
                    )

                    LinearGradient(
                        stops: [
                            .init(color: model.background.color, location: 0.0),
                            .init(color: model.background.color.opacity(0.80), location: 0.11),
                            .init(color: .clear, location: 0.26)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )

                    LinearGradient(
                        stops: [
                            .init(color: model.background.color, location: 0.0),
                            .init(color: model.background.color, location: 0.12),
                            .init(color: .clear, location: 0.34)
                        ],
                        startPoint: .bottom,
                        endPoint: .top
                    )

                    LinearGradient(
                        colors: [model.background.color.opacity(0.75), .clear],
                        startPoint: .top,
                        endPoint: UnitPoint(x: 0.5, y: 0.15)
                    )
                }
                .frame(width: w, height: h)
                .allowsHitTesting(false)

                // 3. Герой строго по центру окна (50% × 50% — .home-hero)
                VStack(spacing: 0) {
                    Text(heroTitle)
                        .font(.system(size: min(62, max(30, w * 0.044)), weight: .light))
                        .tracking(-0.8)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)

                    Text(statsLine)
                        .font(.system(size: 14, weight: .regular))
                        .foregroundStyle(Color.white.opacity(0.62))
                        .frame(minHeight: 21)
                        .padding(.top, 12)

                    GlassEffectContainer(spacing: 10) {
                        VStack(spacing: 10) {
                            if model.connectedCount > 0 {
                                QuadPrimaryPillButton(accent: model.activeAccentColor) {
                                    model.navigate(to: .library)
                                } label: {
                                    Text("Медиатека")
                                }

                                if !model.likedKeys.isEmpty {
                                    QuadGlassPillButton(accent: model.activeAccentColor, disabled: model.isMixing) {
                                        Task { await model.playRandomMix() }
                                    } label: {
                                        HStack(spacing: 9) {
                                            Image(systemName: "shuffle")
                                                .font(.system(size: 13, weight: .medium))
                                                .scaleEffect(x: model.isMixing ? -1 : 1, y: 1)
                                                .animation(model.isMixing ? .easeInOut(duration: 0.45).repeatForever(autoreverses: true) : .default, value: model.isMixing)
                                            Text("Миксануть")
                                        }
                                    }
                                }
                            } else {
                                QuadPrimaryPillButton(accent: model.activeAccentColor) {
                                    model.navigate(to: .accounts)
                                } label: {
                                    Text("Подключить аккаунт")
                                }
                            }
                        }
                    }
                    .padding(.top, 26)
                }
                .frame(maxWidth: min(w * 0.62, 760))
                .position(x: w / 2, y: h / 2)

                // 4. Подпись наведённого трека (.home-caption)
                if let hoveredCaption {
                    VStack {
                        Spacer()
                        Text(hoveredCaption)
                            .font(.system(size: 12))
                            .foregroundStyle(Color.white.opacity(0.76))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .glassEffect(.regular, in: Capsule())
                            .padding(.bottom, 102)
                    }
                    .frame(width: w, height: h)
                    .allowsHitTesting(false)
                    .transition(.opacity)
                }
            }
            .frame(width: w, height: h)
            .clipped()
            .onContinuousHover { phase in
                switch phase {
                case .active(let pt): mouseLocation = pt
                case .ended: mouseLocation = nil
                }
            }
        }
    }

    private func tracksForRow(_ row: Int) -> [Track] {
        let all = model.homeWallTracks
        guard !all.isEmpty else { return [] }
        let chunk = max(1, min(14, all.count))
        var result: [Track] = []
        for i in 0..<chunk {
            result.append(all[(row * 7 + i) % all.count])
        }
        return result
    }

    private var heroTitle: String {
        guard model.connectedCount > 0 else { return "Вся музыка в одном месте" }
        let hour = Calendar.current.component(.hour, from: Date())
        let greet: String
        if hour < 5 { greet = "Доброй ночи" }
        else if hour < 12 { greet = "Доброе утро" }
        else if hour < 18 { greet = "Добрый день" }
        else { greet = "Добрый вечер" }

        if let name = model.primaryAccount?.account, !name.isEmpty {
            return "\(greet), \(name)"
        }
        return greet
    }

    private var statsLine: String {
        guard model.connectedCount > 0 else { return "" }
        let liked = model.libraryCollections.filter { $0.group == .liked }.reduce(0) { $0 + $1.count }
        let albums = model.libraryCollections.filter { $0.group == .albums }.count
        let playlists = model.libraryCollections.filter { $0.group == .playlists || $0.group == .collections }.count
        var parts: [String] = []
        if liked > 0 { parts.append("\(liked) \(AppModel.plural(liked, "трек", "трека", "треков"))") }
        if albums > 0 { parts.append("\(albums) \(AppModel.plural(albums, "альбом", "альбома", "альбомов"))") }
        if playlists > 0 { parts.append("\(playlists) \(AppModel.plural(playlists, "плейлист", "плейлиста", "плейлистов"))") }
        return parts.joined(separator: " · ")
    }
}

private struct CoverWallTile: View {
    let track: Track
    let size: CGFloat
    let roundness: Double
    let onHover: (Bool) -> Void
    let onTap: () -> Void
    @State private var hovered = false

    var body: some View {
        TrackArtworkView(url: track.coverMedium ?? track.cover, size: size, cornerRadius: CGFloat(14.0 * roundness))
            .scaleEffect(hovered ? 1.05 : 1.0)
            .animation(.spring(duration: 0.34, bounce: 0.3), value: hovered)
            .onHover { inside in
                hovered = inside
                onHover(inside)
            }
            .onTapGesture(perform: onTap)
    }
}

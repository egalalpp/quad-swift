import QuadCore
import SwiftUI

/// Главная страница Quad для iPhone: наклонённая бегущая стена обложек + центр + Liquid Glass пилюли.
struct IOSHomeView: View {
    @Environment(IOSAppModel.self) private var model

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let tileSize = min(170, max(125, h * 0.20))
            let gap: CGFloat = 12

            ZStack {
                model.background.color

                // Бегущая стена обложек (строго внутри Color.clear.overlay, чтобы не сдвигать центр!)
                Color.clear
                    .overlay {
                        if !model.homeWallTracks.isEmpty {
                            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                                let t = timeline.date.timeIntervalSinceReferenceDate
                                VStack(spacing: gap) {
                                    ForEach(0..<5, id: \.self) { rowIdx in
                                        let rowTracks = tracksForRow(rowIdx)
                                        let dir: CGFloat = (rowIdx % 2 == 0) ? 1 : -0.8
                                        let step = tileSize + gap
                                        let cycle = max(step * CGFloat(max(rowTracks.count, 1)), 1)
                                        let rawOffset = CGFloat(t * 16.0) * dir
                                        let wrapped = rawOffset.truncatingRemainder(dividingBy: cycle)
                                        let baseOffset = wrapped < 0 ? wrapped + cycle : wrapped

                                        HStack(spacing: gap) {
                                            ForEach(0..<2, id: \.self) { copy in
                                                ForEach(Array(rowTracks.enumerated()), id: \.offset) { idx, track in
                                                    TrackArtworkView(
                                                        url: track.coverMedium ?? track.cover,
                                                        size: tileSize,
                                                        cornerRadius: CGFloat(14.0 * model.roundness)
                                                    )
                                                    .onTapGesture {
                                                        if let fullIdx = model.homeWallTracks.firstIndex(where: { $0.key == track.key }) {
                                                            model.play(tracks: model.homeWallTracks, startingAt: fullIdx)
                                                        }
                                                    }
                                                    .id("\(rowIdx)-\(copy)-\(idx)")
                                                }
                                            }
                                        }
                                        .offset(x: -baseOffset)
                                    }
                                }
                                .rotationEffect(.degrees(-6))
                            }
                        }
                    }
                    .frame(width: w, height: h)
                    .clipped()

                // Затемнение и виньетка (.home-shade)
                ZStack {
                    RadialGradient(
                        colors: [Color.black.opacity(0.84), Color.black.opacity(0.45), Color.black.opacity(0.82)],
                        center: .center,
                        startRadius: 20,
                        endRadius: max(w, h) * 0.65
                    )

                    LinearGradient(
                        colors: [model.background.color.opacity(0.85), .clear],
                        startPoint: .top,
                        endPoint: UnitPoint(x: 0.5, y: 0.22)
                    )

                    LinearGradient(
                        colors: [model.background.color, .clear],
                        startPoint: .bottom,
                        endPoint: UnitPoint(x: 0.5, y: 0.68)
                    )
                }
                .frame(width: w, height: h)
                .allowsHitTesting(false)

                // Тонкая фирменная рамка Quad по периметру экрана
                VStack {
                    QuadHairline(axis: .horizontal, color: Color.white.opacity(0.24))
                        .padding(.horizontal, 28)
                        .padding(.top, 64)
                    Spacer()
                }
                .allowsHitTesting(false)

                // Центр: приветствие, статистика и две Liquid Glass пилюли
                VStack(spacing: 0) {
                    Text(heroTitle)
                        .font(.system(size: 36, weight: .light))
                        .tracking(-0.8)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)

                    if !statsLine.isEmpty {
                        Text(statsLine)
                            .font(.system(size: 14))
                            .foregroundStyle(Color.white.opacity(0.62))
                            .multilineTextAlignment(.center)
                            .padding(.top, 10)
                    }

                    GlassEffectContainer(spacing: 12) {
                        VStack(spacing: 12) {
                            if model.connectedCount > 0 {
                                QuadPrimaryPillButton(accent: model.activeAccentColor, height: 46, horizontalPadding: 28) {
                                    model.selectedTab = .library
                                } label: {
                                    Text("Медиатека")
                                }

                                if !model.likedKeys.isEmpty {
                                    QuadGlassPillButton(
                                        accent: model.activeAccentColor,
                                        height: 46,
                                        horizontalPadding: 26,
                                        disabled: model.isMixing
                                    ) {
                                        Task { await model.playRandomMix() }
                                    } label: {
                                        HStack(spacing: 9) {
                                            Image(systemName: "shuffle")
                                                .font(.system(size: 14, weight: .medium))
                                            Text("Миксануть")
                                        }
                                    }
                                }
                            } else {
                                QuadPrimaryPillButton(accent: model.activeAccentColor, height: 46, horizontalPadding: 28) {
                                    model.selectedTab = .settings
                                } label: {
                                    Text("Подключить аккаунт")
                                }
                            }
                        }
                    }
                    .padding(.top, 28)
                }
                .padding(.horizontal, 28)
                .position(x: w / 2, y: h * 0.47)
            }
            .frame(width: w, height: h)
            .clipped()
        }
        .ignoresSafeArea()
    }

    private func tracksForRow(_ row: Int) -> [Track] {
        let all = model.homeWallTracks
        guard !all.isEmpty else { return [] }
        let chunk = max(1, min(10, all.count))
        var result: [Track] = []
        for i in 0..<chunk {
            result.append(all[(row * 5 + i) % all.count])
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

import QuadCore
import SwiftUI

public func formatDuration(_ seconds: TimeInterval) -> String {
    guard seconds.isFinite && seconds >= 0 else { return "0:00" }
    let total = Int(seconds)
    return String(format: "%d:%02d", total / 60, total % 60)
}

public enum QuadPalette {
    static let text = Color(red: 232 / 255, green: 232 / 255, blue: 232 / 255)
    static let muted = Color(red: 119 / 255, green: 119 / 255, blue: 119 / 255)
    static let line = Color.white.opacity(0.16)
    static let lineHome = Color.white.opacity(0.34)
    static let hover = Color.white.opacity(0.06)
}

// MARK: - Настоящие Liquid Glass кнопки (без белых AppKit-плашек macOS)

/// Главная акцентная пилюля (.home-action-main) с Liquid Glass.
struct QuadPrimaryPillButton<Label: View>: View {
    let accent: Color
    var height: CGFloat = 42
    var horizontalPadding: CGFloat = 22
    var disabled: Bool = false
    let action: () -> Void
    @ViewBuilder let label: () -> Label
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            label()
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color.black)
                .padding(.horizontal, horizontalPadding)
                .frame(height: height)
                .background(accent.opacity(hovered ? 1.0 : 0.92), in: Capsule())
                .glassEffect(.clear.interactive(), in: Capsule())
                .shadow(color: hovered ? accent.opacity(0.38) : .clear, radius: 22)
                .offset(y: hovered && !disabled ? -1.5 : 0)
                .animation(.spring(duration: 0.24), value: hovered)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.42 : 1)
        .onHover { hovered = $0 }
    }
}

/// Прозрачная стеклянная пилюля (.home-action-ghost / чипы) на настоящем Liquid Glass.
struct QuadGlassPillButton<Label: View>: View {
    var active: Bool = false
    var accent: Color = .white
    var height: CGFloat = 42
    var horizontalPadding: CGFloat = 20
    var disabled: Bool = false
    let action: () -> Void
    @ViewBuilder let label: () -> Label
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            label()
                .font(.system(size: height <= 32 ? 12 : 13, weight: active ? .medium : .regular))
                .foregroundStyle(active ? accent : (hovered ? Color.white : Color.white.opacity(0.86)))
                .padding(.horizontal, horizontalPadding)
                .frame(height: height)
                .background(
                    Capsule()
                        .fill(active ? accent.opacity(0.16) : Color.white.opacity(hovered ? 0.12 : 0.06))
                )
                .overlay(
                    Capsule()
                        .strokeBorder(active ? accent.opacity(0.45) : Color.white.opacity(0.14), lineWidth: 0.75)
                )
                .glassEffect(.regular.interactive(), in: Capsule())
                .offset(y: hovered && !disabled ? -1 : 0)
                .animation(.spring(duration: 0.22), value: hovered)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.4 : 1)
        .onHover { hovered = $0 }
    }
}

/// Круглая прозрачная Liquid Glass кнопка (Play/Pause, закрытие страницы трека и т.д.).
struct QuadGlassCircleButton<Label: View>: View {
    var size: CGFloat = 38
    var disabled: Bool = false
    let action: () -> Void
    @ViewBuilder let label: () -> Label
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            label()
                .foregroundStyle(disabled ? QuadPalette.muted : .white)
                .frame(width: size, height: size)
                .background(
                    Circle()
                        .fill(Color.white.opacity(hovered && !disabled ? 0.14 : 0.06))
                )
                .overlay(
                    Circle()
                        .strokeBorder(Color.white.opacity(hovered && !disabled ? 0.34 : 0.18), lineWidth: 0.9)
                )
                .glassEffect(.regular.interactive(), in: Circle())
                .scaleEffect(hovered && !disabled ? 1.05 : 1.0)
                .animation(.spring(duration: 0.22), value: hovered)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .onHover { hovered = $0 }
    }
}

// MARK: - Фирменные линии и фоны

/// Тонкая фирменная линия Quad с плавным растворением на концах (16%..84%).
struct QuadHairline: View {
    enum Axis { case horizontal, vertical }
    let axis: Axis
    var color: Color = QuadPalette.line

    var body: some View {
        Rectangle()
            .fill(color)
            .frame(
                width: axis == .vertical ? 1 : nil,
                height: axis == .horizontal ? 1 : nil
            )
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: .black, location: 0.16),
                        .init(color: .black, location: 0.84),
                        .init(color: .clear, location: 1.0)
                    ],
                    startPoint: axis == .horizontal ? .leading : .top,
                    endPoint: axis == .horizontal ? .trailing : .bottom
                )
            )
    }
}

/// 4 тонкие рамки вокруг обложки (.page-cover-frame / .hero-cover-frame).
struct QuadCoverFrame<Content: View>: View {
    let size: CGFloat
    @ViewBuilder let content: () -> Content

    var body: some View {
        ZStack {
            content()
                .frame(width: size, height: size)

            VStack {
                QuadHairline(axis: .horizontal, color: Color.white.opacity(0.28))
                    .padding(.horizontal, size * 0.12)
                    .offset(y: -12)
                Spacer()
                QuadHairline(axis: .horizontal, color: Color.white.opacity(0.28))
                    .padding(.horizontal, size * 0.12)
                    .offset(y: 12)
            }
            .frame(width: size, height: size)
            .allowsHitTesting(false)

            HStack {
                QuadHairline(axis: .vertical, color: Color.white.opacity(0.28))
                    .padding(.vertical, size * 0.12)
                    .offset(x: -12)
                Spacer()
                QuadHairline(axis: .vertical, color: Color.white.opacity(0.28))
                    .padding(.vertical, size * 0.12)
                    .offset(x: 12)
            }
            .frame(width: size, height: size)
            .allowsHitTesting(false)
        }
        .frame(width: size, height: size)
    }
}

/// Строго ограниченное свечение обложки — НИКОГДА не растягивает родительский контейнер!
struct CoverAmbientGlow: View {
    let url: URL?
    let opacity: Double
    @State private var drift = false

    var body: some View {
        GeometryReader { geo in
            if let url, opacity > 0.005 {
                AsyncImage(url: url) { phase in
                    if case .success(let image) = phase {
                        image
                            .resizable()
                            .scaledToFill()
                            .frame(width: geo.size.width * 1.15, height: geo.size.height * 1.15)
                            .blur(radius: 110)
                            .saturation(1.3)
                            .scaleEffect(drift ? 1.18 : 1.02)
                            .rotationEffect(.degrees(drift ? 18 : 0))
                            .opacity(opacity)
                            .animation(.easeInOut(duration: 24).repeatForever(autoreverses: true), value: drift)
                            .onAppear { drift = true }
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .clipped()
            }
        }
        .allowsHitTesting(false)
    }
}

/// Фирменные минималистичные иконки Quad (1pt stroke).
struct QuadNavIcon: View {
    let view: QuadViewID

    var body: some View {
        Canvas { context, size in
            let sx = size.width / 18.0
            let sy = size.height / 18.0
            let style = StrokeStyle(lineWidth: 1.15, lineCap: .round, lineJoin: .round)

            func stroke(_ path: Path) {
                context.stroke(path, with: .foreground, style: style)
            }

            switch view {
            case .home:
                var p = Path()
                p.move(to: CGPoint(x: 5.5 * sx, y: 3 * sy)); p.addLine(to: CGPoint(x: 12.5 * sx, y: 3 * sy))
                p.move(to: CGPoint(x: 15 * sx, y: 5.5 * sy)); p.addLine(to: CGPoint(x: 15 * sx, y: 12.5 * sy))
                p.move(to: CGPoint(x: 12.5 * sx, y: 15 * sy)); p.addLine(to: CGPoint(x: 5.5 * sx, y: 15 * sy))
                p.move(to: CGPoint(x: 3 * sx, y: 12.5 * sy)); p.addLine(to: CGPoint(x: 3 * sx, y: 5.5 * sy))
                stroke(p)
            case .search:
                var p = Path()
                p.addEllipse(in: CGRect(x: 2.75 * sx, y: 2.75 * sy, width: 10.5 * sx, height: 10.5 * sy))
                p.move(to: CGPoint(x: 12 * sx, y: 12 * sy)); p.addLine(to: CGPoint(x: 15.5 * sx, y: 15.5 * sy))
                stroke(p)
            case .library:
                var p = Path()
                p.move(to: CGPoint(x: 3.5 * sx, y: 3 * sy)); p.addLine(to: CGPoint(x: 3.5 * sx, y: 15 * sy))
                p.move(to: CGPoint(x: 7.5 * sx, y: 3 * sy)); p.addLine(to: CGPoint(x: 7.5 * sx, y: 15 * sy))
                p.move(to: CGPoint(x: 11 * sx, y: 3.4 * sy)); p.addLine(to: CGPoint(x: 14.6 * sx, y: 14.8 * sy))
                stroke(p)
            case .settings:
                var p = Path()
                p.move(to: CGPoint(x: 3 * sx, y: 5.5 * sy)); p.addLine(to: CGPoint(x: 9.75 * sx, y: 5.5 * sy))
                p.move(to: CGPoint(x: 13.25 * sx, y: 5.5 * sy)); p.addLine(to: CGPoint(x: 15 * sx, y: 5.5 * sy))
                p.addEllipse(in: CGRect(x: 9.75 * sx, y: 3.75 * sy, width: 3.5 * sx, height: 3.5 * sy))
                p.move(to: CGPoint(x: 3 * sx, y: 12.5 * sy)); p.addLine(to: CGPoint(x: 4.75 * sx, y: 12.5 * sy))
                p.move(to: CGPoint(x: 8.25 * sx, y: 12.5 * sy)); p.addLine(to: CGPoint(x: 15 * sx, y: 12.5 * sy))
                p.addEllipse(in: CGRect(x: 4.75 * sx, y: 10.75 * sy, width: 3.5 * sx, height: 3.5 * sy))
                stroke(p)
            case .wave:
                var p = Path()
                p.move(to: CGPoint(x: 2 * sx, y: 9 * sy))
                p.addCurve(to: CGPoint(x: 7 * sx, y: 9 * sy), control1: CGPoint(x: 3.7 * sx, y: 3.5 * sy), control2: CGPoint(x: 5.3 * sx, y: 3.5 * sy))
                p.addCurve(to: CGPoint(x: 12 * sx, y: 9 * sy), control1: CGPoint(x: 8.7 * sx, y: 14.5 * sy), control2: CGPoint(x: 10.3 * sx, y: 14.5 * sy))
                p.addCurve(to: CGPoint(x: 16 * sx, y: 7 * sy), control1: CGPoint(x: 13.5 * sx, y: 5.2 * sy), control2: CGPoint(x: 14.8 * sx, y: 5.5 * sy))
                stroke(p)
            default:
                var p = Path()
                p.addEllipse(in: CGRect(x: 5.75 * sx, y: 3 * sy, width: 6.5 * sx, height: 6.5 * sy))
                p.move(to: CGPoint(x: 3 * sx, y: 15.5 * sy))
                p.addCurve(to: CGPoint(x: 15 * sx, y: 15.5 * sy), control1: CGPoint(x: 4.5 * sx, y: 11.2 * sy), control2: CGPoint(x: 13.5 * sx, y: 11.2 * sy))
                stroke(p)
            }
        }
        .frame(width: 18, height: 18)
    }
}

/// Обложка трека/альбома с жёсткой фиксацией размера.
struct TrackArtworkView: View {
    let url: URL?
    let size: CGFloat
    var cornerRadius: CGFloat = 6

    var body: some View {
        AsyncImage(url: url) { phase in
            switch phase {
            case .success(let image):
                image
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipped()
            default:
                ZStack {
                    QuadPalette.hover
                    Image(systemName: "music.note")
                        .font(.system(size: max(12, size * 0.28), weight: .light))
                        .foregroundStyle(QuadPalette.muted)
                }
                .frame(width: size, height: size)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

/// 3 анимированные вертикальные полоски играющего трека (.bars).
struct PlayingBarsView: View {
    let isPlaying: Bool
    let color: Color
    @State private var animate = false

    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(0..<3, id: \.self) { i in
                Capsule()
                    .fill(color)
                    .frame(width: 1.5, height: isPlaying ? (animate ? heightsA[i] : heightsB[i]) : 4)
                    .animation(
                        isPlaying
                            ? .easeInOut(duration: 0.55 + Double(i) * 0.14).repeatForever(autoreverses: true)
                            : .default,
                        value: animate
                    )
            }
        }
        .frame(height: 11, alignment: .bottom)
        .onAppear { animate = true }
    }

    private let heightsA: [CGFloat] = [11, 5, 9]
    private let heightsB: [CGFloat] = [3, 11, 4]
}

/// Кликабельные ссылки на исполнителей трека (.artist-link).
struct ArtistLinksRow: View {
    let track: Track
    var note: String? = nil
    var fontSize: CGFloat = 12
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(track.artistList.enumerated()), id: \.offset) { idx, artist in
                if idx > 0 {
                    Text(", ")
                        .font(.system(size: fontSize))
                        .foregroundStyle(QuadPalette.muted)
                }
                ArtistLinkSpan(name: artist.name, fontSize: fontSize) {
                    model.openEntity(.artist(ArtistItem(
                        provider: track.provider,
                        id: artist.id,
                        collectionId: "artist:\(artist.id)",
                        title: artist.name,
                        subtitle: "Исполнитель",
                        cover: nil
                    )))
                }
            }
            if let note, !note.isEmpty {
                Text(" · \(note)")
                    .font(.system(size: fontSize))
                    .foregroundStyle(QuadPalette.muted)
            }
        }
        .lineLimit(1)
    }
}

private struct ArtistLinkSpan: View {
    let name: String
    let fontSize: CGFloat
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Text(name)
            .font(.system(size: fontSize))
            .foregroundStyle(hovered ? .white : QuadPalette.muted)
            .underline(hovered)
            .lineLimit(1)
            .onHover { hovered = $0 }
            .onTapGesture(perform: action)
    }
}

/// Строка трека 1 в 1 как в collections.css + music.js.
struct TrackRowView: View {
    let index: Int
    let track: Track
    let isCurrent: Bool
    let isPlaying: Bool
    var onRemoveFromPlaylist: (() -> Void)? = nil
    let onPlay: () -> Void
    @Environment(AppModel.self) private var model
    @State private var isHovered = false
    @State private var showPlaylistPopover = false

    var body: some View {
        let coverSide = model.density.coverSize
        let padY = model.density.rowPad
        let radius = CGFloat(6.0 * model.roundness)

        HStack(spacing: 14) {
            ZStack {
                if isHovered {
                    Image(systemName: "play.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(model.activeAccentColor)
                } else if isCurrent {
                    PlayingBarsView(isPlaying: isPlaying, color: model.activeAccentColor)
                } else {
                    Text("\(index + 1)")
                        .font(.system(size: 12).monospacedDigit())
                        .foregroundStyle(QuadPalette.muted)
                }
            }
            .frame(width: 26, height: 18)

            TrackArtworkView(url: track.cover, size: coverSide, cornerRadius: radius)
                .scaleEffect(isHovered ? 1.06 : 1.0)
                .animation(.spring(duration: 0.28), value: isHovered)

            VStack(alignment: .leading, spacing: 2) {
                Text(track.title)
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(isCurrent ? model.activeAccentColor : QuadPalette.text)
                    .lineLimit(1)

                ArtistLinksRow(track: track, fontSize: 12)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let album = track.album, !album.isEmpty {
                AlbumCellLink(track: track, title: album)
                    .frame(maxWidth: 180, alignment: .leading)
            }

            // Кнопки действий строки: Волна · Играть следующим · Лайк · + Плейлист · [× Удалить]
            HStack(spacing: 4) {
                if isHovered {
                    rowIconButton("waveform", help: "Волна по этому треку") {
                        Task { await model.startWave(from: track) }
                    }
                    rowIconButton("text.line.first.and.arrowtriangle.forward", help: "Играть следующим") {
                        model.playNext(track: track)
                    }
                }

                if isHovered || model.isLiked(track) {
                    Button {
                        Task { await model.toggleLike(track) }
                    } label: {
                        Image(systemName: model.isLiked(track) ? "heart.fill" : "heart")
                            .font(.system(size: 13))
                            .foregroundStyle(model.isLiked(track) ? model.activeAccentColor : QuadPalette.muted)
                            .frame(width: 26, height: 26)
                    }
                    .buttonStyle(.plain)
                    .help("Мне нравится")
                }

                if isHovered || showPlaylistPopover {
                    Button {
                        showPlaylistPopover = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 12))
                            .foregroundStyle(QuadPalette.muted)
                            .frame(width: 26, height: 26)
                    }
                    .buttonStyle(.plain)
                    .help("Добавить в плейлист")
                    .popover(isPresented: $showPlaylistPopover, arrowEdge: .bottom) {
                        PlaylistMenuPopover(track: track)
                            .environment(model)
                    }
                }

                if isHovered, let onRemoveFromPlaylist {
                    rowIconButton("xmark", help: "Убрать из плейлиста", action: onRemoveFromPlaylist)
                }
            }

            Text(formatDuration(track.durationSeconds))
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(QuadPalette.muted)
                .frame(width: 38, alignment: .trailing)
        }
        .padding(.vertical, padY)
        .padding(.leading, 6)
        .padding(.trailing, 12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isHovered ? Color.white.opacity(0.07) : (isCurrent ? Color.white.opacity(0.05) : Color.clear))
        )
        .offset(x: isHovered ? 3 : 0)
        .animation(.easeOut(duration: 0.16), value: isHovered)
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture { onPlay() }
        .contextMenu {
            Button("Играть", systemImage: "play.fill") { onPlay() }
            Button("Играть следующим", systemImage: "text.line.first.and.arrowtriangle.forward") {
                model.playNext(track: track)
            }
            Button("Волна по этому треку", systemImage: "waveform") {
                Task { await model.startWave(from: track) }
            }
            Divider()
            Button(model.isLiked(track) ? "Убрать лайк" : "Мне нравится", systemImage: model.isLiked(track) ? "heart.slash" : "heart") {
                Task { await model.toggleLike(track) }
            }
            Button("Не нравится", systemImage: "nosign") {
                Task { await model.dislikeTrack(track) }
            }
            if track.canDownload && !model.downloadedKeys.contains(track.key) {
                Button("Сохранить в папку", systemImage: "arrow.down") {
                    Task { await model.downloadTrack(track) }
                }
            }
        }
    }

    private func rowIconButton(_ systemName: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12))
                .foregroundStyle(QuadPalette.muted)
                .frame(width: 26, height: 26)
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

private struct AlbumCellLink: View {
    let track: Track
    let title: String
    @Environment(AppModel.self) private var model
    @State private var hovered = false

    var body: some View {
        if let albumId = track.albumId {
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(hovered ? .white : QuadPalette.muted)
                .underline(hovered)
                .lineLimit(1)
                .onHover { hovered = $0 }
                .onTapGesture {
                    let sub = [track.artists, track.year.map(String.init)].compactMap { $0 }.joined(separator: " · ")
                    model.openEntity(.album(AlbumItem(
                        provider: track.provider,
                        id: albumId,
                        collectionId: "album:\(albumId)",
                        title: title,
                        subtitle: sub,
                        cover: track.coverMedium
                    )))
                }
        } else {
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(QuadPalette.muted)
                .lineLimit(1)
        }
    }
}

/// Всплывающее меню добавления в плейлист (порт playlist-menu.js) с Liquid Glass.
struct PlaylistMenuPopover: View {
    let track: Track
    @Environment(AppModel.self) private var model
    @State private var newName = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if model.customPlaylists.isEmpty {
                Text("Нет своих плейлистов")
                    .font(.system(size: 12))
                    .foregroundStyle(QuadPalette.muted)
                    .padding(.horizontal, 6)
                    .padding(.top, 4)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(model.customPlaylists) { pl in
                            let added = pl.tracks.contains { $0.key == track.key }
                            Button {
                                Task { await model.toggleTrackInPlaylist(playlistId: pl.id, track: track) }
                            } label: {
                                HStack {
                                    Text(pl.title)
                                        .font(.system(size: 13))
                                        .foregroundStyle(added ? model.activeAccentColor : QuadPalette.text)
                                        .lineLimit(1)
                                    Spacer()
                                    if added {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundStyle(model.activeAccentColor)
                                    }
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(added ? Color.white.opacity(0.08) : Color.clear)
                                )
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxHeight: 180)
            }

            Divider()

            TextField("Новый плейлист", text: $newName)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                .onSubmit {
                    let title = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !title.isEmpty else { return }
                    newName = ""
                    Task {
                        if let created = await model.createPlaylist(title: title) {
                            await model.toggleTrackInPlaylist(playlistId: created.id, track: track)
                        }
                    }
                }
        }
        .padding(10)
        .frame(width: 210)
    }
}

/// Переключатель источников (Все / Яндекс / SoundCloud) в стиле Liquid Glass.
struct SourceSwitcherView: View {
    @Binding var selection: MusicProviderID?
    var allLabel: String = "Все"
    var onChange: (() -> Void)? = nil
    @Environment(AppModel.self) private var model

    var body: some View {
        let connected = model.statuses.filter(\.connected)
        if connected.count > 1 {
            GlassEffectContainer(spacing: 6) {
                HStack(spacing: 6) {
                    QuadGlassPillButton(
                        active: selection == nil,
                        accent: model.activeAccentColor,
                        height: 28,
                        horizontalPadding: 12
                    ) {
                        withAnimation(.snappy) { selection = nil }
                        onChange?()
                    } label: {
                        Text(allLabel)
                    }

                    ForEach(connected) { st in
                        QuadGlassPillButton(
                            active: selection == st.id,
                            accent: model.activeAccentColor,
                            height: 28,
                            horizontalPadding: 12
                        ) {
                            withAnimation(.snappy) { selection = st.id }
                            onChange?()
                        } label: {
                            Text(st.id == .yandex ? "Яндекс" : "SoundCloud")
                        }
                    }
                }
            }
        }
    }
}

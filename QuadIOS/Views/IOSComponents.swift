import QuadCore
import SwiftUI

public func formatDuration(_ seconds: TimeInterval) -> String {
    guard seconds.isFinite && seconds >= 0 else { return "0:00" }
    let total = Int(seconds)
    return String(format: "%d:%02d", total / 60, total % 60)
}

public enum QuadPalette {
    static let text = Color(red: 232 / 255, green: 232 / 255, blue: 232 / 255)
    static let muted = Color(red: 130 / 255, green: 130 / 255, blue: 130 / 255)
    static let line = Color.white.opacity(0.16)
    static let hover = Color.white.opacity(0.07)
}

// MARK: - Настоящие iOS 26 Liquid Glass кнопки

struct QuadPrimaryPillButton<Label: View>: View {
    let accent: Color
    var height: CGFloat = 46
    var horizontalPadding: CGFloat = 24
    var disabled: Bool = false
    let action: () -> Void
    @ViewBuilder let label: () -> Label

    var body: some View {
        Button(action: action) {
            label()
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.black)
                .padding(.horizontal, horizontalPadding)
                .frame(height: height)
                .background(accent.opacity(0.94), in: Capsule())
                .glassEffect(.clear.interactive(), in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.42 : 1)
    }
}

struct QuadGlassPillButton<Label: View>: View {
    var active: Bool = false
    var accent: Color = .white
    var height: CGFloat = 44
    var horizontalPadding: CGFloat = 20
    var disabled: Bool = false
    let action: () -> Void
    @ViewBuilder let label: () -> Label

    var body: some View {
        Button(action: action) {
            label()
                .font(.system(size: height <= 34 ? 13 : 14, weight: active ? .semibold : .regular))
                .foregroundStyle(active ? accent : Color.white.opacity(0.9))
                .padding(.horizontal, horizontalPadding)
                .frame(height: height)
                .background(
                    Capsule()
                        .fill(active ? accent.opacity(0.18) : Color.white.opacity(0.08))
                )
                .overlay(
                    Capsule()
                        .strokeBorder(active ? accent.opacity(0.45) : Color.white.opacity(0.16), lineWidth: 0.75)
                )
                .glassEffect(.regular.interactive(), in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.4 : 1)
    }
}

struct QuadGlassCircleButton<Label: View>: View {
    var size: CGFloat = 44
    var disabled: Bool = false
    let action: () -> Void
    @ViewBuilder let label: () -> Label

    var body: some View {
        Button(action: action) {
            label()
                .foregroundStyle(disabled ? QuadPalette.muted : .white)
                .frame(width: size, height: size)
                .background(Circle().fill(Color.white.opacity(0.08)))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.85))
                .glassEffect(.regular.interactive(), in: Circle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }
}

// MARK: - Фирменные линии, рамки и свечение Quad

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

struct IOSCoverAmbientGlow: View {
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
                            .frame(width: geo.size.width * 1.2, height: geo.size.height * 1.2)
                            .blur(radius: 90)
                            .saturation(1.35)
                            .scaleEffect(drift ? 1.16 : 1.02)
                            .rotationEffect(.degrees(drift ? 14 : 0))
                            .opacity(opacity)
                            .animation(.easeInOut(duration: 22).repeatForever(autoreverses: true), value: drift)
                            .onAppear { drift = true }
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .clipped()
            }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}

struct TrackArtworkView: View {
    let url: URL?
    let size: CGFloat
    var cornerRadius: CGFloat = 8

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

struct PlayingBarsView: View {
    let isPlaying: Bool
    let color: Color
    @State private var animate = false

    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(0..<3, id: \.self) { i in
                Capsule()
                    .fill(color)
                    .frame(width: 2, height: isPlaying ? (animate ? heightsA[i] : heightsB[i]) : 5)
                    .animation(
                        isPlaying
                            ? .easeInOut(duration: 0.55 + Double(i) * 0.14).repeatForever(autoreverses: true)
                            : .default,
                        value: animate
                    )
            }
        }
        .frame(height: 13, alignment: .bottom)
        .onAppear { animate = true }
    }

    private let heightsA: [CGFloat] = [13, 6, 10]
    private let heightsB: [CGFloat] = [4, 13, 5]
}

// MARK: - Строка трека для iPhone

struct IOSTrackRowView: View {
    let track: Track
    let isCurrent: Bool
    let isPlaying: Bool
    var onRemoveFromPlaylist: (() -> Void)? = nil
    let onPlay: () -> Void
    @Environment(IOSAppModel.self) private var model

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                TrackArtworkView(url: track.cover, size: 48, cornerRadius: CGFloat(8.0 * model.roundness))
                if isCurrent {
                    RoundedRectangle(cornerRadius: CGFloat(8.0 * model.roundness), style: .continuous)
                        .fill(Color.black.opacity(0.45))
                        .frame(width: 48, height: 48)
                    PlayingBarsView(isPlaying: isPlaying, color: model.activeAccentColor)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(track.title)
                        .font(.system(size: 15, weight: isCurrent ? .semibold : .regular))
                        .foregroundStyle(isCurrent ? model.activeAccentColor : QuadPalette.text)
                        .lineLimit(1)

                    if model.downloadedKeys.contains(track.key) {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(model.activeAccentColor.opacity(0.8))
                    }
                }

                HStack(spacing: 5) {
                    Text(track.artists)
                        .font(.system(size: 13))
                        .foregroundStyle(QuadPalette.muted)
                        .lineLimit(1)
                    if track.provider == .soundcloud {
                        Text("SC")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(QuadPalette.muted)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Menu {
                trackMenuItems
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15))
                    .foregroundStyle(QuadPalette.muted)
                    .frame(width: 34, height: 34)
                    .contentShape(Rectangle())
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isCurrent ? Color.white.opacity(0.06) : Color.clear)
        )
        .contentShape(Rectangle())
        .onTapGesture(perform: onPlay)
        .contextMenu { trackMenuItems }
    }

    @ViewBuilder
    private var trackMenuItems: some View {
        Button("Играть следующим", systemImage: "text.line.first.and.arrowtriangle.forward") {
            model.playNext(track: track)
        }
        Button("Волна по этому треку", systemImage: "waveform") {
            model.selectedTab = .wave
            Task { await model.startWave(from: track) }
        }
        Button(model.isLiked(track) ? "Убрать лайк" : "Мне нравится",
               systemImage: model.isLiked(track) ? "heart.slash" : "heart") {
            Task { await model.toggleLike(track) }
        }
        Button("Добавить в плейлист", systemImage: "plus") {
            model.playlistSheetTrack = track
        }
        if track.canDownload && !model.downloadedKeys.contains(track.key) {
            Button("Скачать MP3", systemImage: "arrow.down.circle") {
                Task { await model.downloadTrack(track) }
            }
        }
        Divider()
        if let firstArtist = track.artistList.first {
            Button("Исполнитель: \(firstArtist.name)", systemImage: "person") {
                model.openEntity(.artist(ArtistItem(
                    provider: track.provider,
                    id: firstArtist.id,
                    collectionId: "artist:\(firstArtist.id)",
                    title: firstArtist.name,
                    subtitle: "Исполнитель",
                    cover: nil
                )))
            }
        }
        if let albumId = track.albumId, let albumTitle = track.album {
            Button("Альбом: \(albumTitle)", systemImage: "square.stack") {
                model.openEntity(.album(AlbumItem(
                    provider: track.provider,
                    id: albumId,
                    collectionId: "album:\(albumId)",
                    title: albumTitle,
                    subtitle: track.artists,
                    cover: track.coverMedium
                )))
            }
        }
        Button("Скопировать ссылку", systemImage: "link") {
            model.copyTrackLink(track)
        }
        Button("Не нравится", systemImage: "nosign", role: .destructive) {
            Task { await model.dislikeTrack(track) }
        }
        if let onRemoveFromPlaylist {
            Button("Убрать из плейлиста", systemImage: "trash", role: .destructive, action: onRemoveFromPlaylist)
        }
    }
}

struct IOSSourceSwitcherView: View {
    @Binding var selection: MusicProviderID?
    var allLabel: String = "Все"
    var onChange: (() -> Void)? = nil
    @Environment(IOSAppModel.self) private var model

    var body: some View {
        let connected = model.statuses.filter(\.connected)
        if connected.count > 1 {
            GlassEffectContainer(spacing: 6) {
                HStack(spacing: 6) {
                    QuadGlassPillButton(
                        active: selection == nil,
                        accent: model.activeAccentColor,
                        height: 32,
                        horizontalPadding: 14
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
                            height: 32,
                            horizontalPadding: 14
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

struct IOSPlaylistPickerSheet: View {
    let track: Track
    @Environment(IOSAppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var newName = ""

    var body: some View {
        NavigationStack {
            List {
                Section("Добавить в плейлист") {
                    if model.customPlaylists.isEmpty {
                        Text("Пока нет своих плейлистов Quad")
                            .foregroundStyle(QuadPalette.muted)
                    } else {
                        ForEach(model.customPlaylists) { pl in
                            let added = pl.tracks.contains { $0.key == track.key }
                            Button {
                                Task { await model.toggleTrackInPlaylist(playlistId: pl.id, track: track) }
                            } label: {
                                HStack {
                                    Text(pl.title)
                                        .foregroundStyle(added ? model.activeAccentColor : .white)
                                    Spacer()
                                    if added {
                                        Image(systemName: "checkmark")
                                            .foregroundStyle(model.activeAccentColor)
                                    }
                                }
                            }
                        }
                    }
                }

                Section("Создать новый") {
                    HStack {
                        TextField("Название плейлиста", text: $newName)
                        Button("Создать") {
                            let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            newName = ""
                            Task {
                                if let pl = await model.createPlaylist(title: trimmed) {
                                    await model.toggleTrackInPlaylist(playlistId: pl.id, track: track)
                                }
                            }
                        }
                        .disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.black)
            .navigationTitle(track.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .preferredColorScheme(.dark)
    }
}

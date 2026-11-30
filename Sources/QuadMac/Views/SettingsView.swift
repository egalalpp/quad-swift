import AppKit
import QuadCore
import SwiftUI

/// Экран «Аккаунты» 1 в 1 (music.js accountRow).
struct AccountsView: View {
    @Environment(AppModel.self) private var model

    private let plannedServices = ["Spotify", "Apple Music", "YouTube Music", "Локальные файлы"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(model.statuses) { st in
                    HStack {
                        Text(st.name)
                            .font(.system(size: 14))
                            .foregroundStyle(QuadPalette.text)

                        Spacer()

                        HStack(spacing: 18) {
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(st.connected ? QuadPalette.text : Color.clear)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(st.connected ? QuadPalette.text : QuadPalette.muted, lineWidth: 1)
                                    )
                                    .frame(width: 5, height: 5)

                                Text(statusLabel(st))
                                    .font(.system(size: 13))
                                    .foregroundStyle(st.connected ? QuadPalette.text : QuadPalette.muted)
                            }

                            if st.connected {
                                QuadGlassPillButton(accent: model.activeAccentColor, height: 30, horizontalPadding: 14) {
                                    Task { await model.disconnect(providerId: st.id) }
                                } label: {
                                    Text("Выйти")
                                }
                            } else {
                                QuadPrimaryPillButton(accent: model.activeAccentColor, height: 30, horizontalPadding: 14) {
                                    model.authProviderSheet = st.id
                                } label: {
                                    Text("Подключить")
                                }
                            }
                        }
                    }
                    .padding(.vertical, 10)
                }

                ForEach(plannedServices, id: \.self) { name in
                    HStack {
                        Text(name)
                            .font(.system(size: 14))
                            .foregroundStyle(QuadPalette.muted.opacity(0.7))
                        Spacer()
                        HStack(spacing: 8) {
                            Circle()
                                .strokeBorder(QuadPalette.muted.opacity(0.5), lineWidth: 1)
                                .frame(width: 5, height: 5)
                            Text("не подключено")
                                .font(.system(size: 13))
                                .foregroundStyle(QuadPalette.muted.opacity(0.55))
                        }
                    }
                    .padding(.vertical, 10)
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 16)
        }
    }

    private func statusLabel(_ st: ProviderStatus) -> String {
        guard st.connected else { return "не подключено" }
        var parts = [st.account ?? "подключено"]
        if st.hasSubscription == false { parts.append("без Плюса") }
        return parts.joined(separator: " · ")
    }
}

/// Экран «Настройки» 1 в 1 (appearance.js + settings.js) с интерактивным 8-полосным эквалайзером и Liquid Glass.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var newPlaylistTitle = ""
    @State private var confirmDeletePlaylistId: String? = nil

    var body: some View {
        @Bindable var bindableModel = model

        ScrollView {
            VStack(alignment: .leading, spacing: 34) {
                // 1. Внешний вид (appearance.js)
                VStack(alignment: .leading, spacing: 16) {
                    Text("Внешний вид")
                        .font(.system(size: 13))
                        .foregroundStyle(QuadPalette.muted)

                    HStack {
                        Text("Акцент")
                            .font(.system(size: 14))
                            .foregroundStyle(QuadPalette.text)
                        Spacer()
                        HStack(spacing: 10) {
                            ForEach(QuadAccent.allCases) { item in
                                let selected = !model.accentFromCover && model.accent == item
                                Button {
                                    withAnimation(.snappy) {
                                        model.accentFromCover = false
                                        model.accent = item
                                    }
                                } label: {
                                    Circle()
                                        .fill(item.color)
                                        .frame(width: 18, height: 18)
                                        .overlay(
                                            Circle()
                                                .strokeBorder(item.color, lineWidth: selected ? 1.5 : 0)
                                                .padding(-3.5)
                                        )
                                }
                                .buttonStyle(.plain)
                                .help(item.rawValue)
                            }

                            QuadGlassPillButton(
                                active: model.accentFromCover,
                                accent: model.activeAccentColor,
                                height: 26,
                                horizontalPadding: 11
                            ) {
                                withAnimation(.snappy) { model.accentFromCover.toggle() }
                            } label: {
                                Text("Из обложки")
                            }
                        }
                    }

                    HStack {
                        Text("Фон")
                            .font(.system(size: 14))
                            .foregroundStyle(QuadPalette.text)
                        Spacer()
                        GlassEffectContainer(spacing: 6) {
                            HStack(spacing: 6) {
                                ForEach(QuadBackground.allCases) { bg in
                                    QuadGlassPillButton(
                                        active: model.background == bg,
                                        accent: model.activeAccentColor,
                                        height: 28,
                                        horizontalPadding: 12
                                    ) {
                                        withAnimation(.snappy) { model.background = bg }
                                    } label: {
                                        Text(bg.rawValue)
                                    }
                                }
                            }
                        }
                    }

                    HStack {
                        Text("Плотность списка")
                            .font(.system(size: 14))
                            .foregroundStyle(QuadPalette.text)
                        Spacer()
                        GlassEffectContainer(spacing: 6) {
                            HStack(spacing: 6) {
                                ForEach(QuadDensity.allCases) { d in
                                    QuadGlassPillButton(
                                        active: model.density == d,
                                        accent: model.activeAccentColor,
                                        height: 28,
                                        horizontalPadding: 12
                                    ) {
                                        withAnimation(.snappy) { model.density = d }
                                    } label: {
                                        Text(d.rawValue)
                                    }
                                }
                            }
                        }
                    }

                    HStack {
                        Text("Живой фон волны")
                            .font(.system(size: 14))
                            .foregroundStyle(QuadPalette.text)
                        Spacer()
                        GlassEffectContainer(spacing: 6) {
                            HStack(spacing: 6) {
                                ForEach(QuadWaveFX.allCases) { fx in
                                    QuadGlassPillButton(
                                        active: model.waveFX == fx,
                                        accent: model.activeAccentColor,
                                        height: 28,
                                        horizontalPadding: 12
                                    ) {
                                        withAnimation(.snappy) { model.waveFX = fx }
                                    } label: {
                                        Text(fx.rawValue)
                                    }
                                }
                            }
                        }
                    }

                    HStack(spacing: 16) {
                        Text("Скругление обложек")
                            .font(.system(size: 14))
                            .foregroundStyle(QuadPalette.text)
                        Spacer()
                        Slider(value: $bindableModel.roundness, in: 0...1.4)
                            .frame(width: 150)
                            .controlSize(.mini)
                            .tint(model.activeAccentColor)
                    }

                    HStack(spacing: 16) {
                        Text("Свечение обложки")
                            .font(.system(size: 14))
                            .foregroundStyle(QuadPalette.text)
                        Spacer()
                        Slider(value: $bindableModel.glowIntensity, in: 0...0.6)
                            .frame(width: 150)
                            .controlSize(.mini)
                            .tint(model.activeAccentColor)
                    }
                }

                // 2. Эквалайзер (settings.js — кривая Катмулла-Рома + пресеты)
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Эквалайзер")
                            .font(.system(size: 13))
                            .foregroundStyle(QuadPalette.muted)
                        Spacer()
                        Toggle("", isOn: $bindableModel.eqEnabled)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .tint(model.activeAccentColor)
                    }

                    EqualizerCurveView(
                        gains: $bindableModel.eqGains,
                        enabled: $bindableModel.eqEnabled,
                        accent: model.activeAccentColor
                    )
                    .frame(height: 150)

                    GlassEffectContainer(spacing: 8) {
                        HStack(spacing: 8) {
                            ForEach(AppModel.eqPresets, id: \.name) { preset in
                                let matches = preset.gains == model.eqGains
                                QuadGlassPillButton(
                                    active: matches && model.eqEnabled,
                                    accent: model.activeAccentColor,
                                    height: 30,
                                    horizontalPadding: 13
                                ) {
                                    model.eqGains = preset.gains
                                    model.eqEnabled = true
                                } label: {
                                    Text(preset.name)
                                }
                            }
                        }
                    }
                }

                // 3. Папка для музыки
                VStack(alignment: .leading, spacing: 12) {
                    Text("Папка для музыки")
                        .font(.system(size: 13))
                        .foregroundStyle(QuadPalette.muted)

                    HStack(spacing: 10) {
                        Text("~/Music/Quad")
                            .font(.system(size: 13))
                            .foregroundStyle(QuadPalette.text)
                        Spacer()
                        QuadGlassPillButton(accent: model.activeAccentColor, height: 28, horizontalPadding: 12) {
                            Task {
                                let dir = await model.downloadsStore.downloadsFolder
                                try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                                NSWorkspace.shared.open(dir)
                            }
                        } label: {
                            Text("Открыть")
                        }
                    }
                }

                // 4. Мои плейлисты (с 2-кликовым удалением «Удалить» -> «Точно?»)
                VStack(alignment: .leading, spacing: 12) {
                    Text("Мои плейлисты")
                        .font(.system(size: 13))
                        .foregroundStyle(QuadPalette.muted)

                    HStack(spacing: 10) {
                        TextField("Название нового плейлиста", text: $newPlaylistTitle)
                            .textFieldStyle(.plain)
                            .font(.system(size: 14))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                            .onSubmit(submitNewPlaylist)

                        QuadGlassPillButton(
                            accent: model.activeAccentColor,
                            height: 34,
                            horizontalPadding: 14,
                            disabled: newPlaylistTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                            action: submitNewPlaylist
                        ) {
                            Text("Создать")
                        }
                    }

                    if model.customPlaylists.isEmpty {
                        Text("Пока нет своих плейлистов")
                            .font(.system(size: 13))
                            .foregroundStyle(QuadPalette.muted)
                    } else {
                        ForEach(model.customPlaylists) { pl in
                            HStack {
                                Button(pl.title) {
                                    let col = LibraryCollection(
                                        provider: .quad,
                                        id: pl.id,
                                        collectionId: pl.id,
                                        group: .playlists,
                                        title: pl.title,
                                        count: pl.tracks.count,
                                        cover: pl.tracks.first?.coverMedium
                                    )
                                    model.openEntity(.playlist(col))
                                }
                                .font(.system(size: 14))
                                .foregroundStyle(QuadPalette.text)
                                .buttonStyle(.plain)

                                Text("\(pl.tracks.count)")
                                    .font(.system(size: 12).monospacedDigit())
                                    .foregroundStyle(QuadPalette.muted)

                                Spacer()

                                Button(confirmDeletePlaylistId == pl.id ? "Точно?" : "Удалить") {
                                    if confirmDeletePlaylistId == pl.id {
                                        confirmDeletePlaylistId = nil
                                        Task { await model.deletePlaylist(id: pl.id) }
                                    } else {
                                        confirmDeletePlaylistId = pl.id
                                    }
                                }
                                .font(.system(size: 12))
                                .foregroundStyle(confirmDeletePlaylistId == pl.id ? Color.red : QuadPalette.muted)
                                .buttonStyle(.plain)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }

                // 5. Скрытые треки
                VStack(alignment: .leading, spacing: 12) {
                    Text("Скрытые треки")
                        .font(.system(size: 13))
                        .foregroundStyle(QuadPalette.muted)

                    if model.dislikedTracks.isEmpty {
                        Text("Здесь будут треки, которым ты поставил «Не нравится»")
                            .font(.system(size: 13))
                            .foregroundStyle(QuadPalette.muted)
                    } else {
                        ForEach(model.dislikedTracks.reversed()) { item in
                            HStack {
                                Text("\(item.title) — \(item.label)")
                                    .font(.system(size: 13))
                                    .foregroundStyle(QuadPalette.text)
                                    .lineLimit(1)
                                Spacer()
                                QuadGlassPillButton(accent: model.activeAccentColor, height: 26, horizontalPadding: 12) {
                                    Task { await model.undislike(key: item.key) }
                                } label: {
                                    Text("Вернуть")
                                }
                            }
                            .padding(.vertical, 3)
                        }
                    }
                }

                // 6. О приложении
                VStack(alignment: .leading, spacing: 6) {
                    Text("О приложении")
                        .font(.system(size: 13))
                        .foregroundStyle(QuadPalette.muted)
                    Text("Quad Swift 0.4.0 · macOS 26 Liquid Glass")
                        .font(.system(size: 13))
                        .foregroundStyle(QuadPalette.muted)
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 16)
            .frame(maxWidth: 660, alignment: .leading)
        }
    }

    private func submitNewPlaylist() {
        let title = newPlaylistTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        newPlaylistTitle = ""
        Task { _ = await model.createPlaylist(title: title) }
    }
}

/// Интерактивный 8-полосный график эквалайзера со сплайном Катмулла-Рома (порт settings.js).
private struct EqualizerCurveView: View {
    @Binding var gains: [Double]
    @Binding var enabled: Bool
    let accent: Color
    @State private var activeBand: Int? = nil

    private let maxGain: Double = 12.0

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let side: CGFloat = 24
            let graphH = h - 24
            let count = gains.count

            let xFor: (Int) -> CGFloat = { idx in
                side + CGFloat(idx) * (w - side * 2) / CGFloat(max(count - 1, 1))
            }
            let yFor: (Double) -> CGFloat = { g in
                graphH / 2 - CGFloat(g / maxGain) * (graphH / 2 - 12)
            }

            ZStack {
                Canvas { context, _ in
                    // Нулевая линия
                    var zero = Path()
                    zero.move(to: CGPoint(x: side, y: yFor(0)))
                    zero.addLine(to: CGPoint(x: w - side, y: yFor(0)))
                    context.stroke(zero, with: .color(Color.white.opacity(0.14)), lineWidth: 1)

                    // Сплайн Катмулла-Рома
                    let pts = gains.indices.map { CGPoint(x: xFor($0), y: yFor(gains[$0])) }
                    if pts.count > 1 {
                        var curve = Path()
                        curve.move(to: pts[0])
                        for i in 0..<(pts.count - 1) {
                            let before = pts[max(i - 1, 0)]
                            let from = pts[i]
                            let to = pts[i + 1]
                            let after = pts[min(i + 2, pts.count - 1)]
                            let c1 = CGPoint(x: from.x + (to.x - before.x) / 6, y: from.y + (to.y - before.y) / 6)
                            let c2 = CGPoint(x: to.x - (after.x - from.x) / 6, y: to.y - (after.y - from.y) / 6)
                            curve.addCurve(to: to, control1: c1, control2: c2)
                        }
                        context.stroke(
                            curve,
                            with: .color(enabled ? accent : QuadPalette.muted),
                            style: StrokeStyle(lineWidth: 1.5, lineCap: .round)
                        )
                    }

                    // Точки и подписи частот
                    for i in 0..<pts.count {
                        let p = pts[i]
                        let r: CGFloat = (activeBand == i) ? 6.5 : 4.5
                        context.fill(
                            Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                            with: .color(enabled ? accent : QuadPalette.muted)
                        )
                    }
                }

                // Подписи частот снизу
                ForEach(0..<AppModel.eqBands.count, id: \.self) { i in
                    let f = AppModel.eqBands[i]
                    let label = f >= 1000 ? "\(f / 1000)к" : "\(f)"
                    Text(label)
                        .font(.system(size: 10).monospacedDigit())
                        .foregroundStyle(QuadPalette.muted)
                        .position(x: xFor(i), y: h - 8)
                }
            }
            .opacity(enabled ? 1.0 : 0.45)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { val in
                        if activeBand == nil {
                            activeBand = (0..<count).min { abs(xFor($0) - val.location.x) < abs(xFor($1) - val.location.x) }
                        }
                        guard let band = activeBand else { return }
                        let rawGain = Double((graphH / 2 - val.location.y) / (graphH / 2 - 12)) * maxGain
                        let snapped = (max(-maxGain, min(maxGain, rawGain)) * 2).rounded() / 2
                        gains[band] = snapped
                        if !enabled { enabled = true }
                    }
                    .onEnded { _ in activeBand = nil }
            )
        }
    }
}

import QuadCore
import SwiftUI

/// Настройки и Аккаунты Quad для iPhone.
struct IOSSettingsView: View {
    @Environment(IOSAppModel.self) private var model
    @State private var newPlaylistTitle = ""

    var body: some View {
        @Bindable var bindableModel = model

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    // 1. Аккаунты
                    VStack(alignment: .leading, spacing: 10) {
                        sectionHeader("Музыкальные аккаунты")

                        ForEach(model.statuses) { st in
                            HStack(spacing: 12) {
                                Circle()
                                    .fill(st.connected ? QuadPalette.text : Color.clear)
                                    .overlay(Circle().strokeBorder(st.connected ? QuadPalette.text : QuadPalette.muted, lineWidth: 1))
                                    .frame(width: 7, height: 7)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(st.name)
                                        .font(.system(size: 15, weight: .medium))
                                        .foregroundStyle(.white)
                                    Text(statusText(st))
                                        .font(.system(size: 12))
                                        .foregroundStyle(QuadPalette.muted)
                                }

                                Spacer()

                                if st.connected {
                                    QuadGlassPillButton(accent: model.activeAccentColor, height: 32, horizontalPadding: 14) {
                                        Task { await model.disconnect(providerId: st.id) }
                                    } label: {
                                        Text("Выйти")
                                    }
                                } else {
                                    QuadPrimaryPillButton(accent: model.activeAccentColor, height: 32, horizontalPadding: 14) {
                                        model.authProviderSheet = st.id
                                    } label: {
                                        Text("Подключить")
                                    }
                                }
                            }
                            .padding(14)
                            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                    }

                    // 2. Внешний вид Quad
                    VStack(alignment: .leading, spacing: 14) {
                        sectionHeader("Внешний вид")

                        VStack(alignment: .leading, spacing: 14) {
                            Text("Акцент")
                                .font(.system(size: 14))
                                .foregroundStyle(QuadPalette.text)

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 12) {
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
                                                .frame(width: 24, height: 24)
                                                .overlay(
                                                    Circle()
                                                        .strokeBorder(item.color, lineWidth: selected ? 2 : 0)
                                                        .padding(-4)
                                                )
                                        }
                                        .buttonStyle(.plain)
                                    }

                                    QuadGlassPillButton(
                                        active: model.accentFromCover,
                                        accent: model.activeAccentColor,
                                        height: 30,
                                        horizontalPadding: 12
                                    ) {
                                        withAnimation(.snappy) { model.accentFromCover.toggle() }
                                    } label: {
                                        Text("Из обложки")
                                    }
                                }
                                .padding(.vertical, 4)
                            }

                            Text("Фон")
                                .font(.system(size: 14))
                                .foregroundStyle(QuadPalette.text)

                            ScrollView(.horizontal, showsIndicators: false) {
                                GlassEffectContainer(spacing: 6) {
                                    HStack(spacing: 6) {
                                        ForEach(QuadBackground.allCases) { bg in
                                            QuadGlassPillButton(
                                                active: model.background == bg,
                                                accent: model.activeAccentColor,
                                                height: 32,
                                                horizontalPadding: 13
                                            ) {
                                                withAnimation(.snappy) { model.background = bg }
                                            } label: {
                                                Text(bg.rawValue)
                                            }
                                        }
                                    }
                                }
                            }

                            Text("Живой фон волны")
                                .font(.system(size: 14))
                                .foregroundStyle(QuadPalette.text)

                            GlassEffectContainer(spacing: 6) {
                                HStack(spacing: 6) {
                                    ForEach(QuadWaveFX.allCases) { fx in
                                        QuadGlassPillButton(
                                            active: model.waveFX == fx,
                                            accent: model.activeAccentColor,
                                            height: 32,
                                            horizontalPadding: 13
                                        ) {
                                            withAnimation(.snappy) { model.waveFX = fx }
                                        } label: {
                                            Text(fx.rawValue)
                                        }
                                    }
                                }
                            }

                            VStack(alignment: .leading, spacing: 4) {
                                Text("Скругление обложек").font(.system(size: 13)).foregroundStyle(QuadPalette.muted)
                                Slider(value: $bindableModel.roundness, in: 0...1.4).tint(model.activeAccentColor)
                            }

                            VStack(alignment: .leading, spacing: 4) {
                                Text("Свечение обложки").font(.system(size: 13)).foregroundStyle(QuadPalette.muted)
                                Slider(value: $bindableModel.glowIntensity, in: 0...0.6).tint(model.activeAccentColor)
                            }
                        }
                        .padding(16)
                        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }

                    // 3. Оффлайн-треки
                    VStack(alignment: .leading, spacing: 8) {
                        sectionHeader("Скачанная музыка")
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Сохранено треков: \(model.downloadedKeys.count)")
                                .font(.system(size: 15))
                                .foregroundStyle(.white)
                            Text("Файлы MP3 доступны в приложении «Файлы» → «На iPhone» → «Quad».")
                                .font(.system(size: 12))
                                .foregroundStyle(QuadPalette.muted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }

                    // 4. Мои плейлисты
                    VStack(alignment: .leading, spacing: 10) {
                        sectionHeader("Мои плейлисты")
                        HStack(spacing: 8) {
                            TextField("Новый плейлист", text: $newPlaylistTitle)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
                            QuadGlassPillButton(
                                accent: model.activeAccentColor,
                                height: 40,
                                horizontalPadding: 14,
                                disabled: newPlaylistTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            ) {
                                let t = newPlaylistTitle
                                newPlaylistTitle = ""
                                Task { _ = await model.createPlaylist(title: t) }
                            } label: {
                                Text("Создать")
                            }
                        }

                        ForEach(model.customPlaylists) { pl in
                            HStack {
                                Text(pl.title).foregroundStyle(.white)
                                Text("\(pl.tracks.count)").font(.caption).foregroundStyle(QuadPalette.muted)
                                Spacer()
                                Button("Удалить", role: .destructive) {
                                    Task { await model.deletePlaylist(id: pl.id) }
                                }
                                .font(.caption)
                            }
                            .padding(.vertical, 6)
                        }
                    }

                    // 5. Скрытые треки
                    VStack(alignment: .leading, spacing: 10) {
                        sectionHeader("Скрытые треки")
                        if model.dislikedTracks.isEmpty {
                            Text("Здесь будут треки, которым ты поставил «Не нравится»")
                                .font(.system(size: 13))
                                .foregroundStyle(QuadPalette.muted)
                        } else {
                            ForEach(model.dislikedTracks.reversed()) { item in
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.title).font(.subheadline).foregroundStyle(.white).lineLimit(1)
                                        Text(item.label).font(.caption).foregroundStyle(QuadPalette.muted).lineLimit(1)
                                    }
                                    Spacer()
                                    QuadGlassPillButton(accent: model.activeAccentColor, height: 30, horizontalPadding: 12) {
                                        Task { await model.undislike(key: item.key) }
                                    } label: {
                                        Text("Вернуть")
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                        }
                    }

                    // 6. О приложении
                    VStack(alignment: .leading, spacing: 4) {
                        sectionHeader("О приложении")
                        Text("Quad Swift iOS 0.4.0 · iOS 26 Liquid Glass · SideStore Edition")
                            .font(.system(size: 12))
                            .foregroundStyle(QuadPalette.muted)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)
                .padding(.bottom, 140)
            }
            .background(model.background.color.ignoresSafeArea())
            .navigationTitle("Настройки")
        }
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13))
            .foregroundStyle(QuadPalette.muted)
    }

    private func statusText(_ st: ProviderStatus) -> String {
        guard st.connected else { return "не подключено" }
        var parts = [st.account ?? "подключено"]
        if st.hasSubscription == false { parts.append("без Плюса") }
        return parts.joined(separator: " · ")
    }
}

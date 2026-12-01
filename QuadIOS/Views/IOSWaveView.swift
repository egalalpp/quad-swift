import QuadCore
import SwiftUI

/// Шторка «Настройки волны» — открывается по кнопке справа от «Миксануть» на Главной.
struct IOSWaveSettingsSheet: View {
    @Environment(IOSAppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    private var hasCustomFilters: Bool {
        model.waveMode != .mix
            || model.waveSource != nil
            || model.waveFilters.era != nil
            || model.waveFilters.genre != nil
            || model.waveSeed != nil
    }

    var body: some View {
        @Bindable var bindableModel = model

        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 24) {
                    // Источник (если подключено > 1 аккаунта)
                    if model.statuses.filter(\.connected).count > 1 {
                        VStack(alignment: .leading, spacing: 10) {
                            sectionTitle("Источник")
                            IOSSourceSwitcherView(selection: $bindableModel.waveSource, allLabel: "Вперемешку") {
                                model.waveFilters.genre = nil
                                model.waveSeed = nil
                                Task {
                                    let connected = await model.connectedProviders()
                                    model.waveGenres = await model.waveService.topGenres(connected: connected, source: model.waveSource)
                                    await model.applyWaveChanges()
                                }
                            }
                        }
                    }

                    // Режим волны
                    VStack(alignment: .leading, spacing: 10) {
                        sectionTitle("Режим")
                        ScrollView(.horizontal, showsIndicators: false) {
                            GlassEffectContainer(spacing: 8) {
                                HStack(spacing: 8) {
                                    ForEach(WaveMode.allCases) { mode in
                                        chip(mode.title, active: model.waveMode == mode) {
                                            let changed = model.waveMode != mode
                                            withAnimation(.snappy) { model.waveMode = mode }
                                            if changed && model.isWaveActive {
                                                Task { await model.applyWaveChanges() }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Эпоха
                    VStack(alignment: .leading, spacing: 10) {
                        sectionTitle("Эпоха")
                        ScrollView(.horizontal, showsIndicators: false) {
                            GlassEffectContainer(spacing: 8) {
                                HStack(spacing: 8) {
                                    chip("Любая", active: model.waveFilters.era == nil) {
                                        model.waveFilters.era = nil
                                        model.waveSeed = nil
                                        if model.isWaveActive { Task { await model.applyWaveChanges() } }
                                    }
                                    ForEach(WaveEra.allCases) { era in
                                        chip(era.title, active: model.waveFilters.era == era) {
                                            model.waveFilters.era = (model.waveFilters.era == era) ? nil : era
                                            model.waveSeed = nil
                                            if model.isWaveActive { Task { await model.applyWaveChanges() } }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Жанры
                    if !model.waveGenres.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            sectionTitle("Жанр")
                            ScrollView(.horizontal, showsIndicators: false) {
                                GlassEffectContainer(spacing: 8) {
                                    HStack(spacing: 8) {
                                        chip("Любой", active: model.waveFilters.genre == nil) {
                                            model.waveFilters.genre = nil
                                            model.waveSeed = nil
                                            if model.isWaveActive { Task { await model.applyWaveChanges() } }
                                        }
                                        ForEach(model.waveGenres, id: \.self) { genre in
                                            chip(IOSAppModel.genreDisplayName(genre), active: model.waveFilters.genre == genre) {
                                                model.waveFilters.genre = (model.waveFilters.genre == genre) ? nil : genre
                                                model.waveSeed = nil
                                                if model.isWaveActive { Task { await model.applyWaveChanges() } }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Старт от текущего трека
                    VStack(alignment: .leading, spacing: 10) {
                        sectionTitle("От трека")
                        let label = model.waveSeed.map { "От «\($0.title)»" } ?? "От текущего трека"
                        chip(label, active: model.waveSeed != nil, disabled: model.currentTrack == nil && model.waveSeed == nil) {
                            if model.waveSeed != nil {
                                model.waveSeed = nil
                                if model.isWaveActive { Task { await model.applyWaveChanges() } }
                            } else if let cur = model.currentTrack {
                                Task { await model.startWave(from: cur) }
                                dismiss()
                            }
                        }
                    }

                    // Кнопка запуска / обновления волны
                    HStack(spacing: 10) {
                        QuadPrimaryPillButton(
                            accent: model.activeAccentColor,
                            height: 46,
                            horizontalPadding: 24,
                            disabled: model.isLoadingWave
                        ) {
                            Task {
                                if model.isWaveActive {
                                    await model.applyWaveChanges()
                                } else {
                                    await model.startWave()
                                }
                            }
                            dismiss()
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "waveform")
                                    .font(.system(size: 14, weight: .semibold))
                                Text(model.isWaveActive ? "Обновить волну" : "Запустить волну")
                            }
                            .frame(maxWidth: .infinity)
                        }

                        if hasCustomFilters {
                            QuadGlassPillButton(
                                accent: model.activeAccentColor,
                                height: 46,
                                horizontalPadding: 18
                            ) {
                                withAnimation(.snappy) {
                                    model.waveMode = .mix
                                    model.waveSource = nil
                                    model.waveFilters = WaveFilters()
                                    model.waveSeed = nil
                                }
                                if model.isWaveActive {
                                    Task { await model.applyWaveChanges() }
                                }
                            } label: {
                                Text("Сбросить")
                            }
                        }
                    }
                    .padding(.top, 6)
                }
                .padding(20)
            }
            .background(Color.black)
            .navigationTitle("Настройки волны")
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

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(QuadPalette.muted)
    }

    private func chip(_ title: String, active: Bool, disabled: Bool = false, action: @escaping () -> Void) -> some View {
        QuadGlassPillButton(
            active: active,
            accent: model.activeAccentColor,
            height: 34,
            horizontalPadding: 14,
            disabled: disabled,
            action: action
        ) {
            Text(title)
        }
    }
}

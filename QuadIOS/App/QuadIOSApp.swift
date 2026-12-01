import QuadCore
import SwiftUI
import UIKit

@main
struct QuadIOSApp: App {
    @State private var model = IOSAppModel()

    var body: some Scene {
        WindowGroup {
            QuadIOSRootView()
                .environment(model)
                .preferredColorScheme(.dark)
                .tint(model.activeAccentColor)
                .task {
                    await model.bootstrap()
                }
        }
    }
}

/// Главная оболочка iPhone на нативном iOS 26 Liquid Glass TabView с плавающим свайпаемым мини-плеером.
struct QuadIOSRootView: View {
    @Environment(IOSAppModel.self) private var model

    var body: some View {
        @Bindable var bindableModel = model

        ZStack(alignment: .top) {
            TabView(selection: $bindableModel.selectedTab) {
                Tab("Главная", systemImage: "square.dashed", value: IOSTab.home) {
                    IOSHomeView()
                }

                Tab("Медиатека", systemImage: "books.vertical", value: IOSTab.library) {
                    IOSLibraryView()
                }

                Tab("Настройки", systemImage: "slider.horizontal.3", value: IOSTab.settings) {
                    IOSSettingsView()
                }

                Tab("Поиск", systemImage: "magnifyingglass", value: IOSTab.search, role: .search) {
                    IOSSearchView()
                }
            }
            .tabBarMinimizeBehavior(.onScrollDown)
            .modifier(QuadMiniPlayerAccessoryModifier(isVisible: model.currentTrack != nil))

            // Тост-уведомление в верхней зоне (над контентом, с кнопкой «Отменить»)
            if let toast = model.toast {
                HStack(spacing: 12) {
                    Text(toast.text)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    if let label = toast.actionLabel, let run = toast.action {
                        Button(label) {
                            model.toast = nil
                            run()
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(model.activeAccentColor)
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .glassEffect(.regular, in: Capsule())
                .shadow(color: .black.opacity(0.45), radius: 18, y: 6)
                .padding(.top, 12)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .sheet(item: $bindableModel.authProviderSheet) { provider in
            IOSProviderAuthSheet(
                provider: provider,
                onYandexToken: { token in
                    Task { await model.connectYandex(token: token) }
                },
                onSoundCloudCredentials: { creds in
                    Task { await model.connectSoundCloud(credentials: creds) }
                }
            )
        }
        .sheet(isPresented: $bindableModel.showNowPlayingSheet) {
            IOSNowPlayingSheet()
                .environment(model)
        }
        .sheet(isPresented: $bindableModel.showWaveSettingsSheet) {
            IOSWaveSettingsSheet()
                .environment(model)
        }
        .sheet(item: $bindableModel.playlistSheetTrack) { track in
            IOSPlaylistPickerSheet(track: track)
                .environment(model)
        }
    }
}

/// Адаптивное подключение плавающего мини-плеера (на iOS 26.1+ скрывается полностью через isEnabled).
private struct QuadMiniPlayerAccessoryModifier: ViewModifier {
    let isVisible: Bool

    func body(content: Content) -> some View {
        if #available(iOS 26.1, *) {
            content.tabViewBottomAccessory(isEnabled: isVisible) {
                QuadMiniPlayerAccessory()
            }
        } else {
            content.tabViewBottomAccessory {
                if isVisible {
                    QuadMiniPlayerAccessory()
                }
            }
        }
    }
}

/// Плавающий мини-плеер iOS 26 Liquid Glass:
/// - Тап открывает карточку трека
/// - Свайп влево/вправо переключает трек (влево — следующий, вправо — предыдущий/следующий)
/// - Долгое нажатие открывает быстрое меню: Следующий трек / В избранное / Запустить волну.
private struct QuadMiniPlayerAccessory: View {
    @Environment(IOSAppModel.self) private var model
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    @State private var swipeOffset: CGFloat = 0

    var body: some View {
        if let track = model.currentTrack {
            HStack(spacing: 10) {
                HStack(spacing: 10) {
                    TrackArtworkView(
                        url: track.cover,
                        size: placement == .inline ? 28 : 38,
                        cornerRadius: placement == .inline ? 6 : 8
                    )

                    VStack(alignment: .leading, spacing: 1) {
                        Text(track.title)
                            .font(.system(size: placement == .inline ? 13 : 14, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        if placement != .inline {
                            Text(track.artists)
                                .font(.system(size: 12))
                                .foregroundStyle(QuadPalette.muted)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .offset(x: swipeOffset)

                Button {
                    model.player.togglePlayPause()
                } label: {
                    if model.player.isBuffering {
                        ProgressView().tint(.white).frame(width: 30, height: 30)
                    } else {
                        Image(systemName: model.player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 32, height: 32)
                    }
                }
                .buttonStyle(.plain)

                if placement != .inline {
                    Button {
                        model.nextTrack()
                    } label: {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 15))
                            .foregroundStyle(model.hasNextTrack ? .white : QuadPalette.muted)
                            .frame(width: 32, height: 32)
                    }
                    .buttonStyle(.plain)
                    .disabled(!model.hasNextTrack)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
            .onTapGesture {
                model.showNowPlayingSheet = true
            }
            .gesture(
                DragGesture(minimumDistance: 18)
                    .onChanged { value in
                        guard abs(value.translation.width) > abs(value.translation.height) else { return }
                        swipeOffset = max(-56, min(56, value.translation.width * 0.45))
                    }
                    .onEnded { value in
                        let dx = value.translation.width
                        let predicted = value.predictedEndTranslation.width
                        let isHorizontal = abs(dx) > abs(value.translation.height)

                        if isHorizontal && (dx < -38 || predicted < -75) {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            model.nextTrack()
                        } else if isHorizontal && (dx > 38 || predicted > 75) {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            model.previousTrack()
                        }

                        withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                            swipeOffset = 0
                        }
                    }
            )
            .contextMenu {
                Button("Следующий трек", systemImage: "forward.fill") {
                    model.nextTrack()
                }
                .disabled(!model.hasNextTrack)

                Button(
                    model.isLiked(track) ? "Убрать из избранного" : "В избранное",
                    systemImage: model.isLiked(track) ? "heart.slash" : "heart"
                ) {
                    Task { await model.toggleLike(track) }
                }

                Button("Запустить волну", systemImage: "waveform") {
                    Task { await model.startWave(from: track) }
                }
            }
        }
    }
}

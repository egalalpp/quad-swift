import AppKit
import QuadCore
import SwiftUI

final class QuadAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}

@main
struct QuadMacApp: App {
    @NSApplicationDelegateAdaptor(QuadAppDelegate.self) private var delegate
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup("Quad") {
            QuadRootView()
                .environment(model)
                .preferredColorScheme(.dark)
                .tint(model.activeAccentColor)
                .task {
                    await model.bootstrap()
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1100, height: 720)
        .commands {
            CommandGroup(after: .toolbar) {
                Button("Поиск") {
                    model.navigate(to: .search)
                }
                .keyboardShortcut("k", modifiers: .command)

                Button(model.player.isPlaying ? "Пауза" : "Играть") {
                    model.player.togglePlayPause()
                }
                .keyboardShortcut("p", modifiers: .command)

                Button("Следующий трек") {
                    model.nextTrack()
                }
                .keyboardShortcut(.rightArrow, modifiers: .command)

                Button("Предыдущий трек") {
                    model.previousTrack()
                }
                .keyboardShortcut(.leftArrow, modifiers: .command)
            }
        }
    }
}

/// Строго ограниченная архитектурная сетка 1 в 1 как в Quad (style.css) + настоящий Liquid Glass.
struct QuadRootView: View {
    @Environment(AppModel.self) private var model
    @FocusState private var searchFocused: Bool
    @Namespace private var navMarkerNS
    @State private var hoverLeftHandle = false
    @State private var hoverRightHandle = false
    @State private var hoverSeek = false
    @State private var isScrubbing = false
    @State private var scrubFraction: Double = 0
    @State private var dragStartNavW: CGFloat? = nil
    @State private var dragStartQueueW: CGFloat? = nil
    @State private var showPlayerPlaylistPopover = false
    @State private var keyMonitor: Any? = nil

    private let edge: CGFloat = 88
    private let gap: CGFloat = 36

    private var isFullBleed: Bool { model.currentView.isFullBleed }

    var body: some View {
        @Bindable var bindableModel = model

        GeometryReader { rootGeo in
            let w = rootGeo.size.width
            let h = rootGeo.size.height

            ZStack {
                // 1. Фон окна + строго ограниченное свечение обложки
                model.background.color
                    .frame(width: w, height: h)

                if !isFullBleed && !model.showTrackPage {
                    CoverAmbientGlow(url: model.currentTrack?.coverMedium, opacity: model.glowIntensity * 0.45)
                        .frame(width: w, height: h)
                        .clipped()
                }

                // 2. Полноэкранная Главная или Волна (строго в границах w × h!)
                if model.currentView == .home && !model.showTrackPage {
                    HomeView()
                        .frame(width: w, height: h)
                        .clipped()
                } else if model.currentView == .wave && !model.showTrackPage {
                    WaveView()
                        .frame(width: w, height: h)
                        .clipped()
                }

                // 3. Страница трека поверх сцены (под нижним плеером и полосой прогресса!)
                if model.showTrackPage {
                    TrackPageOverlay()
                        .frame(width: w, height: h)
                        .clipped()
                        .transition(.opacity)
                }

                // 4. Основная 3×3 сетка Quad (строго w × h, НИКОГДА не уезжает за края!)
                VStack(spacing: 0) {
                    // Верхняя строка (.head — 88pt, чётко ниже светофора macOS!)
                    HStack(spacing: 0) {
                        Color.clear.frame(width: model.navWidth, height: edge)
                        headerBar
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                            .opacity((isFullBleed || model.showTrackPage) ? 0 : 1)
                            .allowsHitTesting(!isFullBleed && !model.showTrackPage)
                        Color.clear.frame(width: model.queueWidth, height: edge)
                    }
                    .frame(width: w, height: edge)

                    // Средняя строка: nav | stage | queue
                    HStack(spacing: 0) {
                        navSidebar
                            .frame(width: model.navWidth)
                            .frame(maxHeight: .infinity)
                            .opacity(model.showTrackPage ? 0 : 1)
                            .allowsHitTesting(!model.showTrackPage)

                        ZStack {
                            if !isFullBleed && !model.showTrackPage {
                                stageContent
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    .padding(.vertical, 10)
                                    .padding(.horizontal, 6)
                                    .mask(
                                        LinearGradient(
                                            stops: [
                                                .init(color: .clear, location: 0.0),
                                                .init(color: .black, location: 0.03),
                                                .init(color: .black, location: 0.96),
                                                .init(color: .clear, location: 1.0)
                                            ],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                    )
                            }

                            stageLinesAndHandles
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                        queueSidebar
                            .frame(width: model.queueWidth)
                            .frame(maxHeight: .infinity)
                            .opacity((isFullBleed || model.showTrackPage) ? 0 : 1)
                            .allowsHitTesting(!isFullBleed && !model.showTrackPage)
                    }
                    .frame(width: w, height: max(120, h - edge * 2))

                    // Нижняя строка (.player — 88pt, всегда видна и активна)
                    playerFooter
                        .frame(width: w, height: edge)
                }
                .frame(width: w, height: h)

                // 5. Тост с кнопкой действия («Отменить») в Liquid Glass
                if let toast = model.toast {
                    VStack {
                        Spacer()
                        HStack(spacing: 14) {
                            Text(toast.text)
                                .font(.system(size: 13))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            if let label = toast.actionLabel, let run = toast.action {
                                Button(label) {
                                    model.toast = nil
                                    run()
                                }
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(model.activeAccentColor)
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(Color(white: 0.12, opacity: 0.85), in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75))
                        .glassEffect(.regular, in: Capsule())
                        .shadow(color: .black.opacity(0.6), radius: 22, y: 8)
                        .padding(.bottom, model.currentView == .wave ? edge + 66 : edge + 16)
                    }
                    .frame(width: w, height: h)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .frame(width: w, height: h)
            .clipped()
        }
        .ignoresSafeArea(.all, edges: .top)
        .frame(minWidth: 780, minHeight: 500)
        .onAppear {
            if keyMonitor == nil {
                keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                    // Игнорируем, если курсор в текстовом поле
                    if NSApp.keyWindow?.firstResponder is NSTextView {
                        if event.keyCode == 53 { // Escape снимает фокус / закрывает страницу
                            NSApp.keyWindow?.makeFirstResponder(nil)
                        }
                        return event
                    }
                    if event.keyCode == 49 && event.modifierFlags.intersection([.command, .control, .option]).isEmpty {
                        // Space -> Play / Pause
                        if model.currentTrack != nil {
                            model.player.togglePlayPause()
                            return nil
                        }
                    } else if event.keyCode == 53 && model.showTrackPage {
                        // Escape -> Закрыть страницу трека
                        withAnimation(.easeOut(duration: 0.24)) { model.showTrackPage = false }
                        return nil
                    }
                    return event
                }
            }
        }
        .onDisappear {
            if let monitor = keyMonitor {
                NSEvent.removeMonitor(monitor)
                keyMonitor = nil
            }
        }
        .sheet(item: $bindableModel.authProviderSheet) { provider in
            ProviderAuthSheet(
                provider: provider,
                onYandexToken: { token in
                    Task { await model.connectYandex(token: token) }
                },
                onSoundCloudCredentials: { creds in
                    Task { await model.connectSoundCloud(credentials: creds) }
                }
            )
        }
    }

    // MARK: - Header (.head)

    private var headerBar: some View {
        @Bindable var bindableModel = model

        return HStack(alignment: .firstTextBaseline, spacing: 16) {
            if model.currentView == .search {
                TextField("Поиск", text: $bindableModel.searchQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 18, weight: .light))
                    .foregroundStyle(QuadPalette.text)
                    .focused($searchFocused)
                    .onAppear { searchFocused = true }

                Spacer(minLength: 8)

                SourceSwitcherView(selection: $bindableModel.searchSource) {
                    if !model.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Task { await model.performSearch() }
                    }
                }

                Text("⌘ K")
                    .font(.system(size: 12))
                    .foregroundStyle(QuadPalette.muted.opacity(0.7))
            } else {
                Text(model.currentView.title)
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(QuadPalette.text)
                    .lineLimit(1)

                Spacer(minLength: 8)

                if model.currentView == .library {
                    SourceSwitcherView(selection: $bindableModel.librarySource)
                }
            }
        }
        .padding(.horizontal, gap)
        .padding(.bottom, 14)
    }

    // MARK: - Left Nav (.nav)

    private var navSidebar: some View {
        let collapsed = model.navWidth <= 128
        let navItems: [QuadViewID] = [.home, .search, .library, .settings, .wave]

        return VStack(alignment: .leading, spacing: 6) {
            ForEach(navItems) { item in
                navButton(item, collapsed: collapsed)
            }

            Spacer()

            accountNavButton(collapsed: collapsed)
        }
        .padding(.vertical, gap)
        .padding(.leading, collapsed ? 28 : 36)
        .padding(.trailing, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func navButton(_ item: QuadViewID, collapsed: Bool) -> some View {
        let active = model.currentView.navRoot == item
        return Button {
            model.navigate(to: item)
            if item == .wave && !model.isWaveActive && !model.player.isPlaying {
                Task { await model.startWave() }
            }
        } label: {
            ZStack(alignment: .leading) {
                if active {
                    Capsule()
                        .fill(model.activeAccentColor)
                        .frame(width: 12, height: 1.5)
                        .shadow(color: model.activeAccentColor.opacity(0.7), radius: 6)
                        .offset(x: -18)
                        .matchedGeometryEffect(id: "nav-marker", in: navMarkerNS)
                }

                HStack(spacing: 12) {
                    QuadNavIcon(view: item)
                        .foregroundStyle(active ? model.activeAccentColor : QuadPalette.muted)
                        .shadow(color: active ? model.activeAccentColor.opacity(0.55) : .clear, radius: 5)

                    if !collapsed {
                        Text(item.title)
                            .font(.system(size: 14, weight: .regular))
                            .foregroundStyle(active ? .white : QuadPalette.muted)
                            .lineLimit(1)
                    }
                }
                .padding(.vertical, 6)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    Group {
                        if active {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [Color.white.opacity(0.09), Color.white.opacity(0.02), .clear],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                        }
                    }
                )
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func accountNavButton(collapsed: Bool) -> some View {
        let active = model.currentView == .accounts
        let connected = model.connectedCount > 0
        let accountName = model.primaryAccount?.account ?? "Аккаунты"
        let initial = String(accountName.prefix(1)).uppercased()

        return Button {
            model.navigate(to: .accounts)
        } label: {
            ZStack(alignment: .leading) {
                if active {
                    Capsule()
                        .fill(model.activeAccentColor)
                        .frame(width: 12, height: 1.5)
                        .shadow(color: model.activeAccentColor.opacity(0.7), radius: 6)
                        .offset(x: -18)
                        .matchedGeometryEffect(id: "nav-marker", in: navMarkerNS)
                }

                HStack(spacing: 10) {
                    ZStack {
                        if connected {
                            Circle()
                                .strokeBorder(
                                    AngularGradient(
                                        colors: [.white.opacity(0.75), .white.opacity(0.08), .white.opacity(0.5), .white.opacity(0.75)],
                                        center: .center
                                    ),
                                    lineWidth: 1
                                )
                            Text(initial)
                                .font(.system(size: 12))
                                .foregroundStyle(.white)
                        } else {
                            QuadNavIcon(view: .accounts)
                                .foregroundStyle(active ? model.activeAccentColor : QuadPalette.muted)
                        }
                    }
                    .frame(width: 28, height: 28)

                    if !collapsed {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(connected ? accountName : "Аккаунты")
                                .font(.system(size: 13))
                                .foregroundStyle(active ? .white : QuadPalette.muted)
                                .lineLimit(1)
                            if let primary = model.primaryAccount {
                                Text(primary.name)
                                    .font(.system(size: 11))
                                    .foregroundStyle(QuadPalette.muted)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - 4 Hairlines + Interactive Seek Bar + Resizable Handles

    private var stageLinesAndHandles: some View {
        let lineColor = isFullBleed ? QuadPalette.lineHome : QuadPalette.line
        let topLineColor = (model.currentView == .search && searchFocused) ? Color.white.opacity(0.46) : lineColor

        return ZStack {
            // Верхняя линия
            VStack {
                QuadHairline(axis: .horizontal, color: topLineColor)
                    .padding(.horizontal, gap)
                    .opacity(model.showTrackPage ? 0 : 1)
                Spacer()
            }
            .allowsHitTesting(false)

            // Левая и правая линии + перетаскивание ширины
            HStack {
                ZStack {
                    QuadHairline(
                        axis: .vertical,
                        color: hoverLeftHandle ? model.activeAccentColor.opacity(0.5) : lineColor
                    )
                    .padding(.vertical, gap)

                    if !model.showTrackPage && model.currentView != .wave {
                        Capsule()
                            .fill(model.activeAccentColor)
                            .frame(width: 3, height: 44)
                            .shadow(color: model.activeAccentColor.opacity(0.6), radius: 8)
                            .opacity(hoverLeftHandle ? 1 : 0)
                            .scaleEffect(y: hoverLeftHandle ? 1 : 0.4)
                            .animation(.easeOut(duration: 0.2), value: hoverLeftHandle)
                    }
                }
                .frame(width: 14)
                .offset(x: -7)
                .contentShape(Rectangle())
                .opacity(model.showTrackPage ? 0 : 1)
                .onHover { inside in
                    hoverLeftHandle = inside
                    if inside { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
                }
                .onTapGesture(count: 2) {
                    withAnimation(.spring(duration: 0.35)) { model.navWidth = 184 }
                }
                .gesture(
                    DragGesture(coordinateSpace: .global)
                        .onChanged { value in
                            if dragStartNavW == nil { dragStartNavW = model.navWidth }
                            model.navWidth = min(280, max(76, (dragStartNavW ?? 184) + value.translation.width))
                        }
                        .onEnded { _ in dragStartNavW = nil }
                )

                Spacer()

                ZStack {
                    QuadHairline(
                        axis: .vertical,
                        color: hoverRightHandle ? model.activeAccentColor.opacity(0.5) : lineColor
                    )
                    .padding(.vertical, gap)

                    if !model.showTrackPage && model.currentView != .wave {
                        Capsule()
                            .fill(model.activeAccentColor)
                            .frame(width: 3, height: 44)
                            .shadow(color: model.activeAccentColor.opacity(0.6), radius: 8)
                            .opacity(hoverRightHandle ? 1 : 0)
                            .scaleEffect(y: hoverRightHandle ? 1 : 0.4)
                            .animation(.easeOut(duration: 0.2), value: hoverRightHandle)
                    }
                }
                .frame(width: 14)
                .offset(x: 7)
                .contentShape(Rectangle())
                .opacity(model.showTrackPage ? 0 : 1)
                .onHover { inside in
                    hoverRightHandle = inside
                    if inside { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
                }
                .onTapGesture(count: 2) {
                    withAnimation(.spring(duration: 0.35)) { model.queueWidth = 184 }
                }
                .gesture(
                    DragGesture(coordinateSpace: .global)
                        .onChanged { value in
                            if dragStartQueueW == nil { dragStartQueueW = model.queueWidth }
                            model.queueWidth = min(340, max(76, (dragStartQueueW ?? 184) - value.translation.width))
                        }
                        .onEnded { _ in dragStartQueueW = nil }
                )
            }

            // Нижняя линия = интерактивный Seek Bar (.line-bottom + .seek)
            VStack {
                Spacer()
                GeometryReader { geo in
                    let w = max(geo.size.width, 1)
                    let frac = isScrubbing ? scrubFraction : model.player.progress
                    ZStack(alignment: .leading) {
                        QuadHairline(axis: .horizontal, color: lineColor)

                        Rectangle()
                            .fill(model.activeAccentColor)
                            .frame(width: w * frac, height: (hoverSeek || isScrubbing) ? 2 : 1)

                        if model.currentTrack != nil {
                            let dotSize: CGFloat = (hoverSeek || isScrubbing) ? 9 : 5
                            Circle()
                                .fill(model.activeAccentColor)
                                .frame(width: dotSize, height: dotSize)
                                .shadow(color: model.activeAccentColor.opacity(0.7), radius: 5)
                                .offset(x: max(0, min(w, w * frac)) - dotSize / 2)
                                .animation(.easeOut(duration: 0.14), value: hoverSeek)
                        }
                    }
                    .frame(height: 15)
                    .contentShape(Rectangle())
                    .onHover { hoverSeek = $0 }
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { val in
                                guard model.currentTrack != nil else { return }
                                isScrubbing = true
                                scrubFraction = min(1, max(0, val.location.x / w))
                            }
                            .onEnded { val in
                                guard model.currentTrack != nil else { return }
                                let f = min(1, max(0, val.location.x / w))
                                model.player.seek(to: model.player.duration * f)
                                isScrubbing = false
                            }
                    )
                }
                .frame(height: 15)
                .padding(.horizontal, gap)
                .offset(y: 7)
            }
        }
    }

    // MARK: - Right Queue (.queue — ТОЛЬКО предстоящие треки: Следующие + Дальше)

    private var queueSidebar: some View {
        let hideAll = model.queueWidth <= 96
        let showCovers = model.queueWidth >= 232
        let upNext = model.upNext
        let upcoming = model.upcomingTracks

        return VStack(alignment: .leading, spacing: 6) {
            Text("Очередь")
                .font(.system(size: 14))
                .foregroundStyle(QuadPalette.text)

            if upNext.isEmpty && upcoming.isEmpty {
                Text("Пусто")
                    .font(.system(size: 13))
                    .foregroundStyle(QuadPalette.muted)
                Spacer()
            } else {
                ScrollView(showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        if !upNext.isEmpty {
                            Text("Следующие")
                                .font(.system(size: 11))
                                .foregroundStyle(QuadPalette.muted.opacity(0.7))
                                .padding(.top, 8)
                                .padding(.bottom, 2)

                            ForEach(Array(upNext.enumerated()), id: \.offset) { pos, track in
                                QueueEntryRow(
                                    track: track,
                                    showCovers: showCovers,
                                    roundness: model.roundness,
                                    actionIcon: "xmark",
                                    actionHelp: "Убрать из очереди",
                                    onPlay: { model.playUpNext(at: pos) },
                                    onAction: { model.removeUpNext(at: pos) }
                                )
                            }

                            if !upcoming.isEmpty {
                                Text("Дальше")
                                    .font(.system(size: 11))
                                    .foregroundStyle(QuadPalette.muted.opacity(0.7))
                                    .padding(.top, 10)
                                    .padding(.bottom, 2)
                            }
                        }

                        ForEach(upcoming, id: \.index) { item in
                            QueueEntryRow(
                                track: item.track,
                                showCovers: showCovers,
                                roundness: model.roundness,
                                actionIcon: "text.line.first.and.arrowtriangle.forward",
                                actionHelp: "Играть следующим",
                                onPlay: { model.jumpToQueue(index: item.index) },
                                onAction: { model.playNext(track: item.track) }
                            )
                        }
                    }
                    .padding(.top, 4)
                }
            }
        }
        .padding(.top, gap)
        .padding(.bottom, gap)
        .padding(.leading, 26)
        .padding(.trailing, 18)
        .opacity(hideAll ? 0 : 1)
    }

    // MARK: - Bottom Player (.player — ровно по центру, с настоящим Liquid Glass)

    private var playerFooter: some View {
        let hasTrack = model.currentTrack != nil

        return ZStack {
            HStack(spacing: 0) {
                // Левый блок: обложка + название + кликабельные артисты + лайк / плейлист / скачать
                HStack(spacing: 12) {
                    if let track = model.currentTrack {
                        Button {
                            withAnimation(.easeOut(duration: 0.28)) {
                                model.showTrackPage.toggle()
                            }
                        } label: {
                            TrackArtworkView(
                                url: track.coverMedium ?? track.cover,
                                size: 44,
                                cornerRadius: CGFloat(6.0 * model.roundness)
                            )
                        }
                        .buttonStyle(.plain)
                        .help("Открыть страницу трека")

                        VStack(alignment: .leading, spacing: 2) {
                            Text(track.title)
                                .font(.system(size: 14))
                                .foregroundStyle(QuadPalette.text)
                                .lineLimit(1)
                            ArtistLinksRow(track: track, note: model.playbackNote, fontSize: 12)
                        }
                        .frame(maxWidth: 215, alignment: .leading)

                        HStack(spacing: 2) {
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

                            Button {
                                showPlayerPlaylistPopover = true
                            } label: {
                                Image(systemName: "plus")
                                    .font(.system(size: 12))
                                    .foregroundStyle(QuadPalette.muted)
                                    .frame(width: 26, height: 26)
                            }
                            .buttonStyle(.plain)
                            .help("Добавить в плейлист")
                            .popover(isPresented: $showPlayerPlaylistPopover, arrowEdge: .top) {
                                PlaylistMenuPopover(track: track).environment(model)
                            }

                            if track.canDownload {
                                let saved = model.downloadedKeys.contains(track.key)
                                let saving = model.downloadingKeys.contains(track.key)
                                Button {
                                    if !saved && !saving { Task { await model.downloadTrack(track) } }
                                } label: {
                                    Image(systemName: saved ? "checkmark" : "arrow.down")
                                        .font(.system(size: 12))
                                        .foregroundStyle(saved ? model.activeAccentColor : QuadPalette.muted)
                                        .frame(width: 26, height: 26)
                                }
                                .buttonStyle(.plain)
                                .help(saved ? "Сохранено" : "Сохранить в папку")
                            }
                        }
                    } else {
                        Text("Ничего не играет")
                            .font(.system(size: 14))
                            .foregroundStyle(QuadPalette.muted)
                            .padding(.leading, 24)
                    }
                }
                .padding(.leading, 20)

                Spacer()

                // Правый блок: время + громкость
                HStack(spacing: 14) {
                    Text(formatDuration(model.player.currentTime))
                        .font(.system(size: 12).monospacedDigit())
                        .foregroundStyle(QuadPalette.muted)

                    Slider(
                        value: Binding(
                            get: { Double(model.player.volume) },
                            set: { model.player.volume = Float($0) }
                        ),
                        in: 0...1
                    )
                    .frame(width: 84)
                    .controlSize(.mini)
                    .tint(model.activeAccentColor)
                }
                .padding(.trailing, 28)
            }

            // Точный геометрический центр: prev / круглая стеклянная Play/Pause / next + extra справа
            GlassEffectContainer(spacing: 12) {
                HStack(spacing: 14) {
                    Button {
                        model.previousTrack()
                    } label: {
                        Image(systemName: "backward.end.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(hasTrack ? QuadPalette.text : QuadPalette.muted)
                            .frame(width: 30, height: 30)
                    }
                    .buttonStyle(.plain)
                    .disabled(!hasTrack)

                    QuadGlassCircleButton(size: 38, disabled: !hasTrack) {
                        model.player.togglePlayPause()
                    } label: {
                        if model.player.isBuffering {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: model.player.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 14))
                                .offset(x: model.player.isPlaying ? 0 : 1)
                        }
                    }

                    Button {
                        model.nextTrack()
                    } label: {
                        Image(systemName: "forward.end.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(model.hasNextTrack ? QuadPalette.text : QuadPalette.muted)
                            .frame(width: 30, height: 30)
                    }
                    .buttonStyle(.plain)
                    .disabled(!model.hasNextTrack)
                }
            }
            .overlay(alignment: .trailing) {
                HStack(spacing: 4) {
                    Button {
                        if let t = model.currentTrack { Task { await model.dislikeTrack(t) } }
                    } label: {
                        Image(systemName: "nosign")
                            .font(.system(size: 12))
                            .foregroundStyle(QuadPalette.muted)
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.plain)
                    .disabled(!hasTrack)
                    .help("Не нравится")

                    Button {
                        model.shareCurrentTrack()
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 12))
                            .foregroundStyle(QuadPalette.muted)
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.plain)
                    .disabled(!hasTrack)
                    .help("Скопировать ссылку на трек")

                    Button {
                        if let t = model.currentTrack {
                            Task { await model.startWave(from: t) }
                        }
                    } label: {
                        Image(systemName: "waveform")
                            .font(.system(size: 13))
                            .foregroundStyle(model.isWaveActive ? model.activeAccentColor : QuadPalette.muted)
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.plain)
                    .disabled(!hasTrack)
                    .help("Волна по этому треку")
                }
                .offset(x: 112)
            }
        }
    }

    // MARK: - Stage Content

    @ViewBuilder
    private var stageContent: some View {
        switch model.currentView {
        case .search:
            SearchView()
        case .library:
            LibraryView()
        case .settings:
            SettingsView()
        case .accounts:
            AccountsView()
        case .entity(let target):
            EntityDetailView(target: target)
        case .home, .wave:
            EmptyView()
        }
    }
}

private struct QueueEntryRow: View {
    let track: Track
    let showCovers: Bool
    let roundness: Double
    let actionIcon: String
    let actionHelp: String
    let onPlay: () -> Void
    let onAction: () -> Void
    @State private var hovered = false

    var body: some View {
        ZStack(alignment: .trailing) {
            HStack(spacing: showCovers ? 10 : 0) {
                if showCovers {
                    TrackArtworkView(url: track.cover, size: 38, cornerRadius: CGFloat(6.0 * roundness))
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(track.title)
                        .font(.system(size: 13))
                        .foregroundStyle(hovered ? QuadPalette.text : QuadPalette.muted)
                        .lineLimit(1)
                    if showCovers {
                        Text(track.artists)
                            .font(.system(size: 11))
                            .foregroundStyle(QuadPalette.muted.opacity(0.75))
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, showCovers ? 5 : 3)
            .padding(.horizontal, showCovers ? 6 : 0)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(hovered && showCovers ? QuadPalette.hover : Color.clear)
            )
            .contentShape(Rectangle())
            .onTapGesture(perform: onPlay)

            if hovered {
                Button(action: onAction) {
                    Image(systemName: actionIcon)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white)
                        .frame(width: 22, height: 22)
                        .background(Color(white: 0.14, opacity: 0.92), in: Circle())
                }
                .buttonStyle(.plain)
                .help(actionHelp)
                .padding(.trailing, 2)
            }
        }
        .onHover { hovered = $0 }
        .help("\(track.title) — \(track.artists)")
    }
}

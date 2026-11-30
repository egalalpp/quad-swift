import AppKit
import AVFoundation
import Foundation
import MediaPlayer
import Observation
import QuadCore

/// Безопасная обёртка создания MPMediaItemArtwork вне @MainActor:
/// MediaRemote вызывает requestHandler на своей фоновой очереди, поэтому замыкание
/// не должно наследовать @MainActor изоляцию Swift 6.
private enum NowPlayingArtworkHelper {
    static func makeArtwork(from imageData: Data) -> MPMediaItemArtwork? {
        guard let initial = NSImage(data: imageData) else { return nil }
        let size = initial.size
        return MPMediaItemArtwork(boundsSize: size) { _ in
            NSImage(data: imageData) ?? NSImage(size: size)
        }
    }
}

/// Безопасный nonisolated-регистратор системных медиа-команд и KVO.
private final class PlayerCallbackBridge: @unchecked Sendable {
    var statusObservation: NSKeyValueObservation?
    var endObserver: NSObjectProtocol?

    func registerRemoteCommands(
        onPlay: @escaping @Sendable () -> Void,
        onPause: @escaping @Sendable () -> Void,
        onToggle: @escaping @Sendable () -> Void,
        onNext: @escaping @Sendable () -> Void,
        onPrevious: @escaping @Sendable () -> Void,
        onSeek: @escaping @Sendable (TimeInterval) -> Void
    ) {
        let center = MPRemoteCommandCenter.shared()

        center.playCommand.isEnabled = true
        center.playCommand.addTarget { _ in
            onPlay()
            return .success
        }

        center.pauseCommand.isEnabled = true
        center.pauseCommand.addTarget { _ in
            onPause()
            return .success
        }

        center.togglePlayPauseCommand.isEnabled = true
        center.togglePlayPauseCommand.addTarget { _ in
            onToggle()
            return .success
        }

        center.nextTrackCommand.isEnabled = true
        center.nextTrackCommand.addTarget { _ in
            onNext()
            return .success
        }

        center.previousTrackCommand.isEnabled = true
        center.previousTrackCommand.addTarget { _ in
            onPrevious()
            return .success
        }

        center.changePlaybackPositionCommand.isEnabled = true
        center.changePlaybackPositionCommand.addTarget { event in
            guard let posEvent = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            onSeek(posEvent.positionTime)
            return .success
        }
    }

    func observeItem(
        _ item: AVPlayerItem,
        onReady: @escaping @Sendable (TimeInterval?) -> Void,
        onFailed: @escaping @Sendable (String) -> Void,
        onEnded: @escaping @Sendable () -> Void
    ) {
        statusObservation?.invalidate()
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
            self.endObserver = nil
        }

        statusObservation = item.observe(\.status, options: [.new]) { observed, _ in
            switch observed.status {
            case .readyToPlay:
                let dur = observed.duration.seconds
                onReady((dur.isFinite && dur > 0) ? dur : nil)
            case .failed:
                let msg = observed.error?.localizedDescription ?? "Не удалось загрузить аудиопоток"
                onFailed(msg)
            default:
                break
            }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { _ in
            onEnded()
        }
    }

    func clearObservers() {
        statusObservation?.invalidate()
        statusObservation = nil
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
            self.endObserver = nil
        }
    }
}

@MainActor
@Observable
public final class AudioPlayerEngine {
    public var isPlaying: Bool = false
    public var isBuffering: Bool = false
    public var currentTime: TimeInterval = 0
    public var duration: TimeInterval = 0
    public var volume: Float = 0.70 {
        didSet {
            player.volume = volume
            UserDefaults.standard.set(volume, forKey: "quad.volume")
        }
    }
    public var streamQuality: String = ""
    public var isPreview: Bool = false

    public var onTrackEnded: (@MainActor () -> Void)?
    public var onNextCommand: (@MainActor () -> Void)?
    public var onPreviousCommand: (@MainActor () -> Void)?
    public var onToggleCommand: (@MainActor () -> Void)?
    public var onPlaybackError: (@MainActor (String) -> Void)?

    private let player = AVPlayer()
    private let bridge = PlayerCallbackBridge()
    private var timeObserver: Any?
    private var currentTrack: Track?
    private var artworkTask: Task<Void, Never>?

    public init() {
        let savedVol = UserDefaults.standard.object(forKey: "quad.volume") as? Float
        let initialVol = savedVol ?? 0.70
        self.volume = initialVol
        player.volume = initialVol
        player.automaticallyWaitsToMinimizeStalling = true

        setupTimeObserver()
        setupRemoteCommands()
    }

    private func setupTimeObserver() {
        let interval = CMTime(seconds: 0.2, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            let sec = time.seconds
            Task { @MainActor [weak self] in
                guard let self else { return }
                if sec.isFinite && sec >= 0 {
                    self.currentTime = sec
                }
                if let itemDur = self.player.currentItem?.duration.seconds, itemDur.isFinite && itemDur > 0 {
                    self.duration = itemDur
                }
                let ratePlaying = self.player.timeControlStatus == .playing
                if self.isPlaying != ratePlaying {
                    self.isPlaying = ratePlaying
                }
                self.isBuffering = self.player.timeControlStatus == .waitingToPlayAtSpecifiedRate
                self.updateNowPlayingProgress()
            }
        }
    }

    private func setupRemoteCommands() {
        bridge.registerRemoteCommands(
            onPlay: { [weak self] in
                Task { @MainActor in self?.resume() }
            },
            onPause: { [weak self] in
                Task { @MainActor in self?.pause() }
            },
            onToggle: { [weak self] in
                Task { @MainActor in
                    if let onToggle = self?.onToggleCommand { onToggle() }
                    else { self?.togglePlayPause() }
                }
            },
            onNext: { [weak self] in
                Task { @MainActor in self?.onNextCommand?() }
            },
            onPrevious: { [weak self] in
                Task { @MainActor in self?.onPreviousCommand?() }
            },
            onSeek: { [weak self] seconds in
                Task { @MainActor in self?.seek(to: seconds) }
            }
        )
    }

    public func loadAndPlay(track: Track, stream: StreamInfo) {
        currentTrack = track
        currentTime = 0
        duration = max(track.durationSeconds, 1)
        streamQuality = stream.quality
        isPreview = stream.preview
        isBuffering = true

        let asset = AVURLAsset(url: stream.url)
        let item = AVPlayerItem(asset: asset)

        bridge.observeItem(
            item,
            onReady: { [weak self] dur in
                Task { @MainActor in
                    guard let self else { return }
                    self.isBuffering = false
                    if let dur { self.duration = dur }
                }
            },
            onFailed: { [weak self] message in
                Task { @MainActor in
                    guard let self else { return }
                    self.isBuffering = false
                    self.isPlaying = false
                    self.onPlaybackError?(message)
                }
            },
            onEnded: { [weak self] in
                Task { @MainActor in
                    self?.onTrackEnded?()
                }
            }
        )

        player.replaceCurrentItem(with: item)
        player.volume = volume
        player.play()
        isPlaying = true

        updateNowPlayingMetadata(for: track)
    }

    public func pause() {
        player.pause()
        isPlaying = false
        updateNowPlayingProgress()
    }

    public func resume() {
        player.play()
        isPlaying = true
        updateNowPlayingProgress()
    }

    public func togglePlayPause() {
        if isPlaying { pause() } else { resume() }
    }

    public func seek(to seconds: TimeInterval) {
        let clamped = max(0, min(seconds, max(duration, 1)))
        let cmTime = CMTime(seconds: clamped, preferredTimescale: 600)
        player.seek(to: cmTime, toleranceBefore: .zero, toleranceAfter: .zero)
        currentTime = clamped
        updateNowPlayingProgress()
    }

    public func stop() {
        bridge.clearObservers()
        player.pause()
        player.replaceCurrentItem(with: nil)
        isPlaying = false
        isBuffering = false
        currentTime = 0
        duration = 0
        currentTrack = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    public var heardShare: Double {
        guard duration > 1 else { return 0 }
        return min(1.0, max(0.0, currentTime / duration))
    }

    public var progress: Double {
        guard duration > 0 else { return 0 }
        return min(1.0, max(0.0, currentTime / duration))
    }

    // MARK: - Now Playing

    private func updateNowPlayingMetadata(for track: Track) {
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.artists,
            MPMediaItemPropertyPlaybackDuration: track.durationSeconds,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]
        if let album = track.album {
            info[MPMediaItemPropertyAlbumTitle] = album
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        MPNowPlayingInfoCenter.default().playbackState = isPlaying ? .playing : .paused

        artworkTask?.cancel()
        guard let url = track.coverMedium ?? track.cover else { return }
        artworkTask = Task {
            guard let (data, _) = try? await URLSession.shared.data(from: url),
                  !Task.isCancelled,
                  let artwork = NowPlayingArtworkHelper.makeArtwork(from: data) else { return }
            var current = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
            current[MPMediaItemPropertyArtwork] = artwork
            MPNowPlayingInfoCenter.default().nowPlayingInfo = current
        }
    }

    private func updateNowPlayingProgress() {
        guard var info = MPNowPlayingInfoCenter.default().nowPlayingInfo else { return }
        info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = currentTime
        info[MPMediaItemPropertyPlaybackDuration] = duration
        info[MPNowPlayingInfoPropertyPlaybackRate] = isPlaying ? 1.0 : 0.0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        MPNowPlayingInfoCenter.default().playbackState = isPlaying ? .playing : .paused
    }
}

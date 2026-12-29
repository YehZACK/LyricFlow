import Foundation
import MediaPlayer
import MusicKit
import UIKit

public enum PlaybackRepeatMode: String, Sendable, Equatable {
    case off
    case all
    case one
}

public struct TrackCreditsInfo: Sendable, Equatable {
    public let composer: String?
    public let album: String?
    public let artist: String?
    public let genre: String?
    public let releaseYear: String?

    public var formattedComposers: String? {
        guard let raw = composer?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        let parts = raw
            .replacingOccurrences(of: " / ", with: ",")
            .replacingOccurrences(of: "/", with: ",")
            .replacingOccurrences(of: ";", with: ",")
            .components(separatedBy: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return parts.isEmpty ? raw : parts.joined(separator: "、")
    }
}

public struct UpNextTrackInfo: Sendable, Equatable {
    public let title: String
    public let artist: String
    public let artworkURL: URL?
}

/// Monitors system Apple Music playback and provides 2-way synced Shuffle & Repeat controls.
@MainActor
public final class AppleMusicMonitor {
    public var onSnapshot: ((PlaybackSnapshot?) -> Void)?
    public var onArtwork: ((UIImage?) -> Void)?
    public var onPlaybackModesChanged: ((Bool, PlaybackRepeatMode) -> Void)?
    public var onTrackCredits: ((TrackCreditsInfo?) -> Void)?
    public var onUpNextChanged: ((UpNextTrackInfo?) -> Void)?

    private let player = MPMusicPlayerController.systemMusicPlayer
    private var observers: [NSObjectProtocol] = []

    public init() {}

    public var currentShuffleEnabled: Bool {
        switch player.shuffleMode {
        case .songs, .albums:
            return true
        default:
            return false
        }
    }

    public var currentRepeatMode: PlaybackRepeatMode {
        switch player.repeatMode {
        case .one:
            return .one
        case .all:
            return .all
        default:
            return .off
        }
    }

    public func requestAuthorization() async -> Bool {
        let status = await MusicAuthorization.request()
        return status == .authorized
    }

    public func start() {
        stop()
        player.beginGeneratingPlaybackNotifications()

        let center = NotificationCenter.default
        let itemObs = center.addObserver(
            forName: .MPMusicPlayerControllerNowPlayingItemDidChange,
            object: player,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.emitSnapshot()
                self?.syncPlaybackModes()
            }
        }

        let stateObs = center.addObserver(
            forName: .MPMusicPlayerControllerPlaybackStateDidChange,
            object: player,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.emitSnapshot()
                self?.syncPlaybackModes()
            }
        }

        let fgObs = center.addObserver(
            forName: UIApplication.willEnterForegroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.emitSnapshot()
                self?.syncPlaybackModes()
            }
        }

        observers = [itemObs, stateObs, fgObs]
        emitSnapshot()
        syncPlaybackModes()
    }

    public func stop() {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers.removeAll()
        player.endGeneratingPlaybackNotifications()
    }

    public func syncPlaybackModes() {
        onPlaybackModesChanged?(currentShuffleEnabled, currentRepeatMode)
    }

    public func emitSnapshot() {
        guard let item = player.nowPlayingItem,
              let title = item.title, !title.isEmpty else {
            onSnapshot?(nil)
            onArtwork?(nil)
            onTrackCredits?(nil)
            onUpNextChanged?(nil)
            syncPlaybackModes()
            return
        }

        let isPlaying = (player.playbackState == .playing)
        let position = player.currentPlaybackTime.isNaN ? 0 : max(0, player.currentPlaybackTime)
        let snapshot = PlaybackSnapshot(
            trackID: String(item.persistentID),
            title: title,
            artist: item.artist ?? "",
            album: item.albumTitle ?? "",
            duration: item.playbackDuration,
            currentPosition: position,
            networkRTT: 0,
            isPlaying: isPlaying,
            source: .appleMusic
        )
        let img = item.artwork?.image(at: CGSize(width: 480, height: 480))
        onArtwork?(img)

        let releaseYear: String? = item.releaseDate.map {
            String(Calendar.current.component(.year, from: $0))
        }
        let credits = TrackCreditsInfo(
            composer: item.composer,
            album: item.albumTitle,
            artist: item.artist,
            genre: item.genre,
            releaseYear: releaseYear
        )
        onTrackCredits?(credits)
        syncUpNextQueue()

        onSnapshot?(snapshot)
        syncPlaybackModes()
    }

    public func syncUpNextQueue() {
        let queue = SystemMusicPlayer.shared.queue
        let entries = Array(queue.entries)
        guard !entries.isEmpty else {
            onUpNextChanged?(nil)
            return
        }
        if let current = queue.currentEntry,
           let idx = entries.firstIndex(where: { $0.id == current.id }),
           idx + 1 < entries.count {
            let next = entries[idx + 1]
            let info = UpNextTrackInfo(
                title: next.title,
                artist: next.subtitle ?? "",
                artworkURL: next.artwork?.url(width: 120, height: 120)
            )
            onUpNextChanged?(info)
        } else {
            onUpNextChanged?(nil)
        }
    }

    public func togglePlayPause() {
        if player.playbackState == .playing {
            player.pause()
        } else {
            player.play()
        }
    }

    public func nextTrack() { player.skipToNextItem() }
    public func previousTrack() { player.skipToPreviousItem() }

    public func seek(to time: TimeInterval) {
        let clamped = max(0, time)
        player.currentPlaybackTime = clamped
        emitSnapshot()
    }

    /// Background safety poll: detects track switches, pause/resume, or Lock Screen scrubbing even when iOS delays notifications.
    public func pollBackgroundStateIfNeeded(currentSnapshot: PlaybackSnapshot?) {
        let item = player.nowPlayingItem
        let isPlayingNow = (player.playbackState == .playing)
        let posNow = player.currentPlaybackTime.isNaN ? 0 : max(0, player.currentPlaybackTime)

        guard let item, let title = item.title, !title.isEmpty else {
            if currentSnapshot != nil {
                emitSnapshot()
            }
            return
        }

        let newID = String(item.persistentID)
        guard let snap = currentSnapshot else {
            emitSnapshot()
            return
        }

        let expectedPos = snap.currentPosition(offsetMs: 0)
        let drift = abs(posNow - expectedPos)

        if snap.trackID != newID || snap.isPlaying != isPlayingNow || drift > 1.2 {
            emitSnapshot()
        } else {
            syncPlaybackModes()
        }
    }

    public func toggleShuffle() {
        let nextEnabled = !currentShuffleEnabled
        player.shuffleMode = nextEnabled ? .songs : .off
        onPlaybackModesChanged?(nextEnabled, currentRepeatMode)
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 180_000_000)
            self?.syncPlaybackModes()
        }
    }

    public func cycleRepeatMode() {
        let nextMode: PlaybackRepeatMode
        switch currentRepeatMode {
        case .off:
            player.repeatMode = .all
            nextMode = .all
        case .all:
            player.repeatMode = .one
            nextMode = .one
        case .one:
            player.repeatMode = .none
            nextMode = .off
        }
        onPlaybackModesChanged?(currentShuffleEnabled, nextMode)
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 180_000_000)
            self?.syncPlaybackModes()
        }
    }
}

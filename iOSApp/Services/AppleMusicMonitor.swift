import Foundation
import MediaPlayer
import MusicKit
import UIKit

/// Monitors system Apple Music playback and immediately recalculates the Anchor Clock on every state change.
@MainActor
public final class AppleMusicMonitor {
    public var onSnapshot: ((PlaybackSnapshot?) -> Void)?
    public var onArtwork: ((UIImage?) -> Void)?
    private let player = MPMusicPlayerController.systemMusicPlayer
    private var observers: [NSObjectProtocol] = []

    public init() {}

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
            Task { @MainActor in self?.emitSnapshot() }
        }

        let stateObs = center.addObserver(
            forName: .MPMusicPlayerControllerPlaybackStateDidChange,
            object: player,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.emitSnapshot() }
        }

        observers = [itemObs, stateObs]
        emitSnapshot()
    }

    public func stop() {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers.removeAll()
        player.endGeneratingPlaybackNotifications()
    }

    public func emitSnapshot() {
        guard let item = player.nowPlayingItem,
              let title = item.title, !title.isEmpty else {
            onSnapshot?(nil)
            onArtwork?(nil)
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
        onSnapshot?(snapshot)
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
}

import AVFoundation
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
    public let artworkData: Data?

    public init(title: String, artist: String, artworkURL: URL? = nil, artworkData: Data? = nil) {
        self.title = title
        self.artist = artist
        self.artworkURL = artworkURL
        self.artworkData = artworkData
    }
}

/// Monitors system Apple Music playback and provides 2-way synced Shuffle & Repeat controls.
@MainActor
public final class AppleMusicMonitor {
    public var onSnapshot: ((PlaybackSnapshot?) -> Void)?
    public var onArtwork: ((UIImage?) -> Void)?
    public var onPlaybackModesChanged: ((Bool, PlaybackRepeatMode) -> Void)?
    public var onTrackCredits: ((TrackCreditsInfo?) -> Void)?
    public var onUpNextChanged: ((UpNextTrackInfo?) -> Void)?
    public var onUpNextQueueChanged: (([UpNextTrackInfo]) -> Void)?
    public var onAudioFormatChanged: ((AudioFormatInfo?) -> Void)?

    private let player = MPMusicPlayerController.systemMusicPlayer
    private var observers: [NSObjectProtocol] = []
    private var upNextTask: Task<Void, Never>?
    private var audioFormatTask: Task<Void, Never>?
    private var renderedArtworkKey: [String]?
    private var lastFormatIdentity: String?
    private var queueIdentity: [String]?
    private var lastShuffle: Bool?

    private func clearQueue() {
        upNextTask?.cancel()
        upNextTask = nil
        queueIdentity = nil
        onUpNextChanged?(nil)
        onUpNextQueueChanged?([])
    }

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
        lastShuffle = nil
        audioFormatTask?.cancel()
        audioFormatTask = nil
        lastFormatIdentity = nil
        renderedArtworkKey = nil
        clearQueue()
        player.endGeneratingPlaybackNotifications()
    }

    public func syncPlaybackModes() {
        let shuffle = currentShuffleEnabled
        if shuffle != lastShuffle {
            lastShuffle = shuffle
            if shuffle { clearQueue() }
            else if let item = player.nowPlayingItem { syncUpNextQueue(for: item) }
        }
        onPlaybackModesChanged?(shuffle, currentRepeatMode)
    }

    public func emitSnapshot() {
        guard let item = player.nowPlayingItem,
              let title = item.title, !title.isEmpty else {
            onSnapshot?(nil)
            renderedArtworkKey = nil
            onArtwork?(nil)
            onTrackCredits?(nil)
            onAudioFormatChanged?(nil)
            lastFormatIdentity = nil
            clearQueue()
            syncPlaybackModes()
            return
        }

        let isPlaying = (player.playbackState == .playing)
        let sample = player.currentPlaybackTime
        let sampledAt = Date()
        let position = sample.isFinite ? max(0, sample) : 0
        let snapshot = PlaybackSnapshot(
            trackID: String(item.persistentID),
            storeID: item.playbackStoreID,
            title: title,
            artist: item.artist ?? "",
            album: item.albumTitle ?? "",
            duration: item.playbackDuration,
            currentPosition: position,
            networkRTT: 0,
            isPlaying: isPlaying,
            source: .appleMusic,
            referenceDate: sampledAt
        )
        // Request the native aspect ratio when the media item provides one.
        if let artwork = item.artwork {
            let size = artwork.bounds.size
            let ratio = size.width > 0 && size.height > 0 ? size.width / size.height : 1
            let target = CGSize(width: min(1024, 1024 * ratio), height: min(1024, 1024 / ratio))
            let key = [snapshot.trackID, item.playbackStoreID, title, snapshot.artist, snapshot.album,
                       String(describing: size)]
            if key != renderedArtworkKey {
                let image = artwork.image(at: target)
                // Missing covers must remain retryable when the system finishes downloading them.
                renderedArtworkKey = image == nil ? nil : key
                onArtwork?(image)
            }
        } else {
            renderedArtworkKey = nil
            onArtwork?(nil)
        }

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
        syncAudioFormat(for: item)
        syncUpNextQueue(for: item)

        onSnapshot?(snapshot)
        syncPlaybackModes()
    }


    /// MusicKit reports availability, not the codec or output of the external player.
    private func syncAudioFormat(for item: MPMediaItem) {
        let storeID = item.playbackStoreID
        let local = !item.isCloudItem && !item.hasProtectedAsset && item.assetURL != nil
        let identity = "\(storeID)|\(item.persistentID)|\(item.title ?? "")|\(local)"
        guard identity != lastFormatIdentity else { return }
        lastFormatIdentity = identity
        audioFormatTask?.cancel()
        onAudioFormatChanged?(.appleMusic(localFile: local))
        guard !local, !storeID.isEmpty, storeID != "0", MusicAuthorization.currentStatus == .authorized else { return }
        audioFormatTask = Task { [weak self] in
            do {
                let request = MusicCatalogResourceRequest<Song>(matching: \.id, equalTo: MusicItemID(storeID))
                let response = try await request.response()
                guard !Task.isCancelled, let self, self.lastFormatIdentity == identity,
                      let song = response.items.first, song.id.rawValue == storeID,
                      let variants = song.audioVariants else { return }
                let name: String
                if variants.contains(.dolbyAtmos) { name = "杜比全景聲" }
                else if variants.contains(.highResolutionLossless) { name = "高解析無損" }
                else if variants.contains(.lossless) { name = "無損" }
                else if variants.contains(.dolbyAudio) { name = "杜比音訊" }
                else { return }
                self.onAudioFormatChanged?(.appleMusic(localFile: false, catalogFormat: name))
            } catch {
                // Keep the service badge even when the catalog is unavailable.
            }
        }
    }

    /// 1) Fast local MPMediaQuery for library tracks (instant + embedded artwork)
    /// 2) Free iTunes Search/Lookup fallback for streaming Apple Music tracks when Shuffle is off
    public func syncUpNextQueue(for currentItem: MPMediaItem) {
        guard !currentShuffleEnabled else {
            clearQueue()
            return
        }

        // A streamed item can have persistentID 0. Include its metadata and
        // invalidate the previous queue before a delayed lookup can complete.
        let identity = [String(currentItem.persistentID), currentItem.title ?? "",
                        currentItem.artist ?? "", currentItem.albumTitle ?? ""]
        guard identity != queueIdentity else { return }
        clearQueue()
        queueIdentity = identity

        // Tier 1: Local library album order
        if currentItem.albumPersistentID != 0 {
            let predicate = MPMediaPropertyPredicate(
                value: currentItem.albumPersistentID,
                forProperty: MPMediaItemPropertyAlbumPersistentID
            )
            let query = MPMediaQuery.songs()
            query.addFilterPredicate(predicate)
            if let albumItems = query.items, albumItems.count > 1 {
                let sorted = albumItems.sorted { a, b in
                    if a.discNumber != b.discNumber {
                        return a.discNumber < b.discNumber
                    }
                    return a.albumTrackNumber < b.albumTrackNumber
                }
                if let idx = sorted.firstIndex(where: { $0.persistentID == currentItem.persistentID }),
                   idx + 1 < sorted.count {
                    let nextItem = sorted[idx + 1]
                    if let nextTitle = nextItem.title, !nextTitle.isEmpty {
                        let thumbData = nextItem.artwork?
                            .image(at: CGSize(width: 96, height: 96))?
                            .jpegData(compressionQuality: 0.72)
                        let firstInfo = UpNextTrackInfo(
                            title: nextTitle,
                            artist: nextItem.artist ?? "",
                            artworkURL: nil,
                            artworkData: thumbData
                        )
                        let queueInfos: [UpNextTrackInfo] = sorted[(idx + 1)..<min(sorted.count, idx + 13)].compactMap { item in
                            guard let t = item.title, !t.isEmpty else { return nil }
                            let d = item.artwork?.image(at: CGSize(width: 96, height: 96))?.jpegData(compressionQuality: 0.72)
                            return UpNextTrackInfo(title: t, artist: item.artist ?? "", artworkURL: nil, artworkData: d)
                        }
                        onUpNextChanged?(firstInfo)
                        onUpNextQueueChanged?(queueInfos)
                        return
                    }
                }
            }
        }

        // Tier 2: Streaming catalog lookup.
        let title = currentItem.title ?? ""
        let artist = currentItem.artist ?? ""
        let album = currentItem.albumTitle ?? ""
        let trackNum = currentItem.albumTrackNumber

        guard !title.isEmpty, !album.isEmpty else {
            onUpNextChanged?(nil)
            return
        }

        upNextTask = Task { [weak self] in
            let queueList = await Self.fetchUpcomingAlbumTracksFromITunes(
                title: title,
                artist: artist,
                album: album,
                currentTrackNumber: trackNum
            )
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard let self, self.queueIdentity == identity else { return }
                self.onUpNextChanged?(queueList.first)
                self.onUpNextQueueChanged?(queueList)
            }
        }
    }

    private static func fetchUpcomingAlbumTracksFromITunes(
        title: String,
        artist: String,
        album: String,
        currentTrackNumber: Int
    ) async -> [UpNextTrackInfo] {
        let primaryArtist = artist
            .components(separatedBy: ",")
            .first?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? artist
        let searchTerm = "\(album) \(primaryArtist)"

        var searchComp = URLComponents(string: "https://itunes.apple.com/search")
        searchComp?.queryItems = [
            URLQueryItem(name: "term", value: searchTerm),
            URLQueryItem(name: "entity", value: "album"),
            URLQueryItem(name: "limit", value: "5")
        ]
        guard let searchURL = searchComp?.url else { return [] }

        do {
            let (sData, sResp) = try await URLSession.shared.data(from: searchURL)
            guard (sResp as? HTTPURLResponse)?.statusCode == 200 else { return [] }
            let albumRes = try JSONDecoder().decode(ITunesSearchResponse.self, from: sData)
            let albumLower = album.lowercased()
            let bestAlbum = albumRes.results.first {
                ($0.collectionName ?? "").lowercased() == albumLower
            } ?? albumRes.results.first
            guard let collectionID = bestAlbum?.collectionId else { return [] }

            var lookupComp = URLComponents(string: "https://itunes.apple.com/lookup")
            lookupComp?.queryItems = [
                URLQueryItem(name: "id", value: String(collectionID)),
                URLQueryItem(name: "entity", value: "song")
            ]
            guard let lookupURL = lookupComp?.url else { return [] }
            let (lData, lResp) = try await URLSession.shared.data(from: lookupURL)
            guard (lResp as? HTTPURLResponse)?.statusCode == 200 else { return [] }
            let lookupRes = try JSONDecoder().decode(ITunesSearchResponse.self, from: lData)

            let tracks = lookupRes.results
                .filter { $0.wrapperType == "track" && ($0.trackName ?? "").isEmpty == false }
                .sorted { a, b in
                    let da = a.discNumber ?? 1
                    let db = b.discNumber ?? 1
                    if da != db { return da < db }
                    return (a.trackNumber ?? 0) < (b.trackNumber ?? 0)
                }

            let titleLower = title.lowercased()
            let currentIdx: Int? = tracks.firstIndex { t in
                let tn = (t.trackName ?? "").lowercased()
                return tn == titleLower || tn.hasPrefix(titleLower) || titleLower.hasPrefix(tn)
            } ?? (currentTrackNumber > 0 ? tracks.firstIndex(where: { $0.trackNumber == currentTrackNumber }) : nil)

            guard let idx = currentIdx, idx + 1 < tracks.count else { return [] }
            return tracks[(idx + 1)..<min(tracks.count, idx + 13)].compactMap { next in
                guard let nextTitle = next.trackName, !nextTitle.isEmpty else { return nil }
                return UpNextTrackInfo(
                    title: nextTitle,
                    artist: next.artistName ?? artist,
                    artworkURL: next.artworkUrl100.flatMap { URL(string: $0) },
                    artworkData: nil
                )
            }
        } catch {
            return []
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
        let sample = player.currentPlaybackTime
        let sampledAt = Date()
        let posNow = sample.isFinite ? max(0, sample) : 0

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

        let expectedPos = snap.currentPosition(at: sampledAt, offsetMs: 0)
        let drift = abs(posNow - expectedPos)

        if (snap.duration <= 0 && item.playbackDuration > 0) || snap.trackID != newID || snap.storeID != item.playbackStoreID || snap.album != (item.albumTitle ?? "") || snap.title != title || snap.artist != (item.artist ?? "")
            || snap.isPlaying != isPlayingNow || drift > 0.125 {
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


private struct ITunesSearchResponse: Decodable {
    struct Entry: Decodable {
        let wrapperType: String?
        let collectionId: Int?
        let collectionName: String?
        let trackName: String?
        let artistName: String?
        let trackNumber: Int?
        let discNumber: Int?
        let artworkUrl100: String?
    }
    let results: [Entry]
}

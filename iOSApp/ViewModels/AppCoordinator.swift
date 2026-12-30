import AVFoundation
import Foundation
import SwiftData
import SwiftUI
import UIKit

enum RadioCommand { case shuffle, playPause, previous, next }

@MainActor
@Observable
public final class AppCoordinator {
    // Public UI State
    public var selectedSource: MusicSource = .appleMusic
    public var snapshot: PlaybackSnapshot?
    public var lyrics: LyricsDocument?
    public var candidateLyrics: [LyricsDocument] = []
    public var activeLineIndex: Int?
    public var showTranslation: Bool = true
    /// Opt-in Live Activity with user-configurable pause timeout.
    public var liveActivityEnabled: Bool = UserDefaults.standard.bool(forKey: "lf_liveActivityEnabled") {
        didSet { UserDefaults.standard.set(liveActivityEnabled, forKey: "lf_liveActivityEnabled") }
    }
    public var lockScreenShowTranslation: Bool = (UserDefaults.standard.object(forKey: "lf_lockShowTrans") as? Bool ?? true) {
        didSet { UserDefaults.standard.set(lockScreenShowTranslation, forKey: "lf_lockShowTrans"); pushLiveActivityUpdate(startIfNeeded: false) }
    }
    public var liveActivityAutoCloseSeconds: Int = UserDefaults.standard.integer(forKey: "lf_liveAutoCloseSec") {
        didSet { UserDefaults.standard.set(liveActivityAutoCloseSeconds, forKey: "lf_liveAutoCloseSec") }
    }
    public var lockGlassCompatibility = UserDefaults.standard.bool(forKey: "lf_lockGlassCompatibility") {
        didSet {
            UserDefaults.standard.set(lockGlassCompatibility, forKey: "lf_lockGlassCompatibility")
            pushLiveActivityUpdate(startIfNeeded: false)
        }
    }
    public var lockFontSize: String = UserDefaults.standard.string(forKey: "lf_islandFontSize") ?? "standard" {
        didSet { UserDefaults.standard.set(lockFontSize, forKey: "lf_islandFontSize"); pushLiveActivityUpdate(startIfNeeded: false) }
    }
    public var lockUseArtworkColor: Bool = (UserDefaults.standard.object(forKey: "lf_islandUseArtColor") as? Bool ?? true) {
        didSet { UserDefaults.standard.set(lockUseArtworkColor, forKey: "lf_islandUseArtColor"); pushLiveActivityUpdate(startIfNeeded: false) }
    }
    public var pipEnabled: Bool = false
    public var statusMessage: String = "尚未播放音樂"

    // Route & Track Offset State
    public var currentRoute: AudioRouteProfile
    public var trackOffsetMs: Double = 0
    public var globalOffsetMs: Double = UserDefaults.standard.double(forKey: "lf_globalOffsetMs") {
        didSet { UserDefaults.standard.set(globalOffsetMs, forKey: "lf_globalOffsetMs"); timingChanged() }
    }
    public var separateCarPlayOffset: Bool = UserDefaults.standard.bool(forKey: "lf_separateCarPlayOffset") {
        didSet { UserDefaults.standard.set(separateCarPlayOffset, forKey: "lf_separateCarPlayOffset"); timingChanged() }
    }
    public var carPlayOffsetMs: Double = UserDefaults.standard.double(forKey: "lf_carPlayOffsetMs") {
        didSet { UserDefaults.standard.set(carPlayOffsetMs, forKey: "lf_carPlayOffsetMs"); timingChanged() }
    }
    public var disableWordByWord: Bool = UserDefaults.standard.bool(forKey: "lf_disableWordByWord") {
        didSet { UserDefaults.standard.set(disableWordByWord, forKey: "lf_disableWordByWord") }
    }
    public var openFullScreenOnLaunch: Bool = UserDefaults.standard.bool(forKey: "lf_openFullScreenOnLaunch") {
        didSet { UserDefaults.standard.set(openFullScreenOnLaunch, forKey: "lf_openFullScreenOnLaunch") }
    }
    public var convertSimplifiedToTraditional: Bool = (UserDefaults.standard.object(forKey: "lf_convertSimpToTrad") as? Bool ?? true) {
        didSet { UserDefaults.standard.set(convertSimplifiedToTraditional, forKey: "lf_convertSimpToTrad") }
    }
    public var isMarkedInstrumental: Bool = false
    public var isFavorite: Bool = false
    public var isShuffleEnabled: Bool = false
    public var repeatMode: PlaybackRepeatMode = .off
    public var trackCredits: TrackCreditsInfo?
    public var audioFormat: AudioFormatInfo?
    public var upNextTrack: UpNextTrackInfo?
    public var upNextQueue: [UpNextTrackInfo] = []
    public var artworkImage: UIImage?
    public var blurredArtworkImage: UIImage?
    public var artworkPalette: ArtworkPalette = .fallback

    // Services
    public let appleMusic = AppleMusicMonitor()
    public let spotify = SpotifyMonitor()
    public let shazam = ShazamMonitor()
    public let store = StoreManager()
    private let fetcher = LyricsFetcher()
    private let translator = LyricTranslator()
    private let syncClock = SyncClockEngine()
    private let liveActivity = LiveActivityManager()
    private let pipController = PiPFloatingLyricsController()

    /// Zero artificial lead-time so lyrics match the exact audio timestamp (no early jump, no delay).
    private let defaultLeadOffsetMs: Double = 0
    @ObservationIgnored private var backgroundSync: UIBackgroundTaskIdentifier = .invalid
    @ObservationIgnored private var inBackground = false
    /// Finish the current playback synchronization during the finite background
    /// grace period. Never restart the task until another foreground session.
    public func handleScenePhase(_ phase: ScenePhase) {
        inBackground = phase == .background
        guard liveActivityEnabled else { return }
        if phase == .active {
            finishBackgroundSync()
            if selectedSource == .appleMusic { appleMusic.emitSnapshot() }
            tickSync()
            pushLiveActivityUpdate(startIfNeeded: true)
        } else if phase == .background, snapshot?.isPlaying == true, backgroundSync == .invalid {
            backgroundSync = UIApplication.shared.beginBackgroundTask(withName: "Finish lyric sync") { [weak self] in
                Task { @MainActor in self?.finishBackgroundSync() }
            }
            tickSync()
            pushLiveActivityUpdate(startIfNeeded: false)
        }
    }

    private func finishBackgroundSync() {
        guard backgroundSync != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundSync)
        backgroundSync = .invalid
    }

    private var modelContext: ModelContext?
    private var tickTask: Task<Void, Never>?
    private var pauseDismissTask: Task<Void, Never>?
    private var lyricLoadTask: Task<Void, Never>?
    private var translationTask: Task<Void, Never>?
    private var lastLoadedTrackKey: String?
    private var routeObserver: NSObjectProtocol?
    private var modeSyncTickCounter: Int = 0

    public init() {
        self.currentRoute = syncClock.currentAudioRoute()
        wireCallbacks()
        observeAudioRouteChanges()
        startTicker()
        SyncLockLyricsIntent.refresh = { [weak self] in
            guard let self, self.liveActivityEnabled, self.liveActivity.isRunning else { return }
            if self.selectedSource == .appleMusic { self.appleMusic.emitSnapshot() }
            self.syncActiveLine()
            self.pushLiveActivityUpdate(startIfNeeded: false)
            await self.liveActivity.flush()
        }
    }

    public func attachModelContext(_ context: ModelContext) {
        self.modelContext = context
    }

    public func startMonitoring() {
        appleMusic.stop()
        spotify.stopPolling()
        shazam.stop()

        switch selectedSource {
        case .appleMusic:
            Task {
                _ = await appleMusic.requestAuthorization()
                appleMusic.start()
            }
        case .spotify:
            if spotify.isConnected {
                spotify.startPolling()
            } else {
                statusMessage = "請先登入 Spotify 帳號"
            }
        case .shazam:
            shazam.startSmartListening()
        }
    }

    public func switchSource(to source: MusicSource) {
        let changed = (selectedSource != source)
        selectedSource = source
        if changed {
            resetCurrentTrackState(for: source)
        }
        startMonitoring()
    }

    private func resetCurrentTrackState(for source: MusicSource) {
        cancelPauseDismissTimer()
        lyricLoadTask?.cancel()
        translationTask?.cancel()
        lastLoadedTrackKey = nil

        snapshot = nil
        lyrics = nil
        candidateLyrics = []
        activeLineIndex = nil
        isMarkedInstrumental = false
        isFavorite = false
        trackCredits = nil
        radioRefresh?.cancel()
        radioNotice = nil
        seekError = nil
        audioFormat = nil
        upNextTrack = nil
        upNextQueue = []
        artworkImage = nil
        blurredArtworkImage = nil
        artworkPalette = .fallback

        switch source {
        case .spotify:
            statusMessage = spotify.isConnected ? "正在取得 Spotify 播放歌曲..." : "請先登入 Spotify 帳號"
        case .appleMusic:
            statusMessage = "正在同步 Apple Music..."
        case .shazam:
            statusMessage = "準備辨識歌曲..."
        }
        syncSharedStore()
        stopLiveLyrics()
    }

    private func stopLiveLyrics() {
        finishBackgroundSync()
        liveActivity.stop()
    }

    public func toggleLiveActivity(_ enabled: Bool) {
        liveActivityEnabled = enabled
        if enabled {
            if snapshot?.isPlaying == true {
                pushLiveActivityUpdate(startIfNeeded: true)
            }
        } else {
            cancelPauseDismissTimer()
            stopLiveLyrics()
        }
    }

    public func refreshHomeWidget() {
        syncArtworkToSharedStore(artworkImage)
        syncSharedStore()
    }

    private func syncArtworkToSharedStore(_ image: UIImage?) {
        guard let image else {
            SharedStore.saveArtworkData(nil)
            return
        }
        let targetSide: CGFloat = 180
        let scale = min(targetSide / max(image.size.width, 1), targetSide / max(image.size.height, 1), 1.0)
        let newSize = CGSize(width: max(1, image.size.width * scale), height: max(1, image.size.height * scale))
        let renderer = UIGraphicsImageRenderer(size: newSize)
        let thumb = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
        SharedStore.saveArtworkData(thumb.jpegData(compressionQuality: 0.72))
    }

    public func togglePiP() {
        if pipController.isActive {
            pipController.stop()
            pipEnabled = false
        } else {
            let line = currentLineText ?? "等待播放音樂..."
            pipController.start(initialLine: line, translation: currentTranslatedText)
            pipEnabled = true
        }
    }

    public func updateRouteOffset(_ ms: Double) {
        currentRoute.offsetMilliseconds = ms
        syncClock.saveRouteProfile(currentRoute)
        timingChanged()
    }

    public func updateTrackOffset(_ ms: Double) {
        trackOffsetMs = ms
        saveCurrentTrackPreference()
        timingChanged()
    }

    private func timingChanged() {
        syncActiveLine()
        pushLiveActivityUpdate(startIfNeeded: false)
        syncSharedStore()
    }

    public func markCurrentTrackInstrumental(_ flag: Bool) {
        isMarkedInstrumental = flag
        if let snap = snapshot, flag {
            lyrics = LyricsDocument.instrumental(title: snap.title, artist: snap.artist, duration: snap.duration)
        }
        saveCurrentTrackPreference()
        syncSharedStore()
    }

    // A rejected match is independent of instrumental status and saved local files.
    private func coverOnly(_ track: PlaybackSnapshot) -> Bool {
        let key = "lf_coverOnly." + track.importKey
        if let choice = UserDefaults.standard.object(forKey: key) as? Bool { return choice }
        // Previously reported mismatch. Explicitly enabling matching overrides this default.
        let base = track.title.components(separatedBy: CharacterSet(charactersIn: "(（")).first
        return base?.trimmingCharacters(in: .whitespaces) == "麻克與林送夫"
            && track.artist.uppercased().contains("AMILI")
    }

    var prefersCoverForTrack: Bool {
        guard let snapshot else { return false }
        return coverOnly(snapshot)
    }

    func setCoverOnly(_ enabled: Bool) {
        guard let snap = snapshot else { return }
        UserDefaults.standard.set(enabled, forKey: "lf_coverOnly." + snap.importKey)
        lyricLoadTask?.cancel()
        translationTask?.cancel()
        lyrics = nil
        candidateLyrics = []
        activeLineIndex = nil
        timingChanged()
        if !enabled {
            lastLoadedTrackKey = nil
            handleSnapshot(snap)
        }
    }

    public func selectCandidateLyric(_ doc: LyricsDocument) {
        guard !usingImportedLyrics, !prefersCoverForTrack,
              candidateLyrics.contains(doc) else { return }
        lyricLoadTask?.cancel()
        translationTask?.cancel()
        lyrics = doc
        activeLineIndex = nil
        isMarkedInstrumental = doc.isInstrumental
        saveCurrentTrackPreference(lockedID: doc.id, cachedDoc: doc)
        timingChanged()
        if let key = lastLoadedTrackKey {
            triggerTranslationIfNeeded(for: doc, trackKey: key)
        }
    }

    public func manualSearch(title: String, artist: String) async {
        guard let snap = snapshot else { return }
        let result = await fetcher.searchCandidates(
            title: title,
            artist: artist,
            album: snap.album,
            duration: snap.duration
        )
        guard !Task.isCancelled, !usingImportedLyrics, snapshot?.importKey == snap.importKey else { return }
        guard !coverOnly(snap) else { return }
        candidateLyrics = LyricMatch(title: snap.title, artist: snap.artist, duration: snap.duration).filter(result)
    }

    var usingImportedLyrics: Bool { lyrics?.id.hasPrefix("local_") == true }

    private func applyImportedLyrics(_ document: LyricsDocument) {
        // Keep the file's own translation. Don't submit local text to translation services.
        lyrics = document
        candidateLyrics = []
        activeLineIndex = nil
        isMarkedInstrumental = false
        timingChanged()
    }

    func removeImportedLyrics(for track: PlaybackSnapshot) throws {
        guard snapshot?.importKey == track.importKey else { throw ImportedLyrics.Failure.trackChanged }
        guard let context = modelContext, let record = fetchTrackPreference(trackKey: track.importKey)
        else { throw ImportedLyrics.Failure.storage }
        context.delete(record)
        do { try context.save() }
        catch {
            context.insert(record)
            throw ImportedLyrics.Failure.storage
        }
        lastLoadedTrackKey = nil
        handleSnapshot(snapshot)
    }

    public func applyArtwork(_ image: UIImage?) {
        artworkImage = image
        if let image {
            artworkPalette = ArtworkColorExtractor.extractPalette(from: image)
            blurredArtworkImage = ArtworkColorExtractor.makePreBlurredBackdrop(from: image)
        } else {
            artworkPalette = .fallback
            blurredArtworkImage = nil
        }
    }

    public var radioNotice: String?
    @ObservationIgnored private var radioRefresh: Task<Void, Never>?

    /// Do not fake playback state when the app only recognizes ambient audio.
    func performRadioAction(_ command: RadioCommand) {
        radioRefresh?.cancel()
        radioNotice = nil
        switch selectedSource {
        case .shazam:
            radioNotice = "識歌模式只能辨識環境音樂。請先切換至 Apple Music 或 Spotify。"
        case .spotify:
            guard spotify.isConnected else {
                radioNotice = "請先在設定中登入 Spotify，再選擇播放裝置。"
                return
            }
            sendRadioCommand(command)
        case .appleMusic:
            let before = snapshot
            let shuffle = isShuffleEnabled
            sendRadioCommand(command)
            // A system-player notification can arrive late or be coalesced.
            radioRefresh = Task { [weak self] in
                for delay in [250_000_000, 650_000_000] {
                    try? await Task.sleep(nanoseconds: UInt64(delay))
                    guard !Task.isCancelled, let self, self.selectedSource == .appleMusic else { return }
                    self.appleMusic.pollBackgroundStateIfNeeded(currentSnapshot: self.snapshot)
                }
                guard let self else { return }
                guard let after = self.snapshot else {
                    self.radioNotice = "請確認已允許音樂存取，並先在 Apple Music 播放一首歌。"
                    return
                }
                guard let before else { return }
                if command == .playPause && before.isPlaying == after.isPlaying {
                    self.radioNotice = "Apple Music 尚未切換播放狀態，請確認音樂權限或回到音樂 App 查看。"
                } else if command == .shuffle && shuffle == self.isShuffleEnabled {
                    self.radioNotice = "Apple Music 尚未變更隨機播放，請確認目前的播放佇列。"
                } else if (command == .next || command == .previous),
                          before.trackID == after.trackID, before.title == after.title,
                          abs(before.currentPosition() - after.currentPosition()) < 0.5 {
                    self.radioNotice = "曲目尚未切換，請確認 Apple Music 佇列有可切換的歌曲。"
                }
            }
        }
    }

    private func sendRadioCommand(_ command: RadioCommand) {
        switch command {
        case .shuffle: toggleShuffle()
        case .playPause: togglePlayPause()
        case .previous: previousTrack()
        case .next: nextTrack()
        }
    }

    public func togglePlayPause() {
        switch selectedSource {
        case .appleMusic:
            appleMusic.togglePlayPause()
        case .spotify:
            spotify.togglePlayPause(currentlyPlaying: snapshot?.isPlaying == true)
        case .shazam:
            break
        }
    }

    public func previousTrack() {
        switch selectedSource {
        case .appleMusic:
            appleMusic.previousTrack()
        case .spotify:
            spotify.previousTrack()
        case .shazam:
            break
        }
    }

    public func nextTrack() {
        switch selectedSource {
        case .appleMusic:
            appleMusic.nextTrack()
        case .spotify:
            spotify.nextTrack()
        case .shazam:
            break
        }
    }

    public func toggleShuffle() {
        switch selectedSource {
        case .appleMusic:
            appleMusic.toggleShuffle()
        case .spotify:
            spotify.setShuffle(!isShuffleEnabled)
        case .shazam:
            break
        }
    }

    public func cycleRepeatMode() {
        switch selectedSource {
        case .appleMusic:
            appleMusic.cycleRepeatMode()
        case .spotify:
            let nextMode: PlaybackRepeatMode = {
                switch repeatMode {
                case .off: return .all
                case .all: return .one
                case .one: return .off
                }
            }()
            repeatMode = nextMode
            spotify.setRepeat(nextMode)
        case .shazam:
            break
        }
    }

    public func refreshAppleMusicPlaybackModes() {
        guard selectedSource == .appleMusic else { return }
        appleMusic.syncPlaybackModes()
    }

    public var effectiveGlobalAndRouteOffsetMs: Double {
        let isCarPlay = currentRoute.displayName.localizedCaseInsensitiveContains("carplay")
        let routeMs = (isCarPlay && separateCarPlayOffset) ? carPlayOffsetMs : currentRoute.offsetMilliseconds
        // Automatically compensate iOS hardware/Bluetooth output latency (e.g. AirPods ~150-250ms)
        // only when no explicit route offset is already set, preventing lyrics from running early.
        let hardwareLatencyMs = routeMs == 0
            ? min(400, max(0, AVAudioSession.sharedInstance().outputLatency * 1000.0))
            : 0
        return globalOffsetMs + routeMs - hardwareLatencyMs
    }

    public func clearLyricsCache() -> Int {
        guard let context = modelContext else { return 0 }
        let descriptor = FetchDescriptor<TrackPreference>()
        guard let all = try? context.fetch(descriptor) else { return 0 }
        var cleared = 0
        for pref in all {
            if !ImportedLyrics.isSavedCopy(pref.trackKey), pref.cachedLyricsJSON != nil {
                pref.cachedLyricsJSON = nil
                cleared += 1
            }
        }
        try? context.save()
        lastLoadedTrackKey = nil
        lyrics = nil
        candidateLyrics = []
        activeLineIndex = nil
        if let snap = snapshot {
            handleSnapshot(snap)
        }
        return cleared
    }

    public func forceSyncNow() {
        tickSync()
    }

    public var seekError: String?

    public func seek(to time: TimeInterval) {
        guard time.isFinite else { return }
        if selectedSource == .spotify {
            guard let snap = snapshot, snap.source == .spotify else { return }
            seekError = nil
            spotify.seek(to: time, duration: snap.duration, trackID: snap.trackID)
            return // Only Spotify's response can move the playback clock.
        }
        let clamped = max(0, time)
        if selectedSource == .appleMusic {
            appleMusic.seek(to: clamped)
        } else if let snap = snapshot {
            snapshot = PlaybackSnapshot(
                trackID: snap.trackID,
                title: snap.title,
                artist: snap.artist,
                album: snap.album,
                duration: snap.duration,
                currentPosition: clamped,
                networkRTT: 0,
                isPlaying: snap.isPlaying,
                source: snap.source,
                artworkURLString: snap.artworkURLString
            )
        }
        tickSync()
        if liveActivityEnabled && snapshot?.isPlaying == true {
            pushLiveActivityUpdate(startIfNeeded: true)
        }
    }

    public func toggleFavorite() {
        isFavorite.toggle()
        saveCurrentTrackPreference()
        if selectedSource == .spotify, let trackID = snapshot?.trackID {
            let newState = isFavorite
            Task { _ = await spotify.setTrackLiked(trackID: trackID, liked: newState) }
        }
    }

    private func loadRemoteArtworkIfNeeded(from urlString: String?) {
        guard let urlString, let url = URL(string: urlString) else { return }
        Task {
            if let (data, _) = try? await URLSession.shared.data(from: url),
               let img = UIImage(data: data), self.snapshot?.artworkURLString == urlString,
               self.snapshot?.source != .appleMusic {
                self.applyArtwork(img)
                self.pushLiveActivityUpdate(startIfNeeded: false)
            }
        }
    }

    public var currentLineText: String? {
        guard let lyrics, let idx = activeLineIndex, lyrics.lines.indices.contains(idx) else { return nil }
        return lyrics.lines[idx].text
    }

    public var currentTranslatedText: String? {
        guard showTranslation, let lyrics, let idx = activeLineIndex, lyrics.lines.indices.contains(idx) else { return nil }
        return lyrics.lines[idx].translatedText
    }

    // MARK: - Private Wiring
    private func wireCallbacks() {
        appleMusic.onSnapshot = { [weak self] snap in
            guard let self, self.selectedSource == .appleMusic else { return }
            self.handleSnapshot(snap)
        }
        appleMusic.onArtwork = { [weak self] img in
            guard let self, self.selectedSource == .appleMusic else { return }
            self.applyArtwork(img)
        }
        appleMusic.onPlaybackModesChanged = { [weak self] shuffle, rep in
            guard let self, self.selectedSource == .appleMusic else { return }
            if self.isShuffleEnabled != shuffle { self.isShuffleEnabled = shuffle }
            if self.repeatMode != rep { self.repeatMode = rep }
        }
        appleMusic.onTrackCredits = { [weak self] credits in
            guard let self, self.selectedSource == .appleMusic else { return }
            if self.trackCredits != credits { self.trackCredits = credits }
        }
        appleMusic.onUpNextChanged = { [weak self] next in
            guard let self, self.selectedSource == .appleMusic else { return }
            if self.upNextTrack != next { self.upNextTrack = next }
        }
        appleMusic.onUpNextQueueChanged = { [weak self] list in
            guard let self, self.selectedSource == .appleMusic else { return }
            if self.upNextQueue != list { self.upNextQueue = list }
        }
        appleMusic.onAudioFormatChanged = { [weak self] format in
            guard let self, self.selectedSource == .appleMusic else { return }
            if self.audioFormat != format { self.audioFormat = format }
        }
        spotify.onSnapshot = { [weak self] snap in
            guard let self, self.selectedSource == .spotify else { return }
            self.audioFormat = snap != nil ? AudioFormatInfo(label: "Spotify 串流音訊", iconName: "waveform") : nil
            self.handleSnapshot(snap)
        }
        spotify.onControlError = { [weak self] message in
            guard let self, self.selectedSource == .spotify else { return }
            self.radioNotice = message
        }
        spotify.onSeekError = { [weak self] message in
            guard let self, self.selectedSource == .spotify else { return }
            self.seekError = message
        }
        spotify.onStatusChange = { [weak self] msg in
            guard let self, self.selectedSource == .spotify else { return }
            self.statusMessage = msg
        }
        spotify.onPlaybackModesChanged = { [weak self] shuffle, rep in
            guard let self, self.selectedSource == .spotify else { return }
            if self.isShuffleEnabled != shuffle { self.isShuffleEnabled = shuffle }
            if self.repeatMode != rep { self.repeatMode = rep }
        }
        shazam.onSnapshot = { [weak self] snap in
            guard let self, self.selectedSource == .shazam else { return }
            self.handleSnapshot(snap)
        }
        shazam.onStatusChange = { [weak self] msg in self?.statusMessage = msg }
    }

    private func observeAudioRouteChanges() {
        routeObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.currentRoute = self.syncClock.currentAudioRoute()
                self.timingChanged()
            }
        }
    }

    private func handleSnapshot(_ newSnapshot: PlaybackSnapshot?) {
        if let snap = newSnapshot, snap.source != selectedSource {
            return
        }
        let previousImportKey = snapshot?.importKey
        let hadSnapshot = snapshot != nil
        snapshot = newSnapshot
        guard let snap = newSnapshot else {
            applyArtwork(nil)
            lyricLoadTask?.cancel()
            translationTask?.cancel()
            lyrics = nil
            candidateLyrics = []
            activeLineIndex = nil
            lastLoadedTrackKey = nil
            statusMessage = "目前沒有正在播放的音樂"
            if hadSnapshot || liveActivity.isRunning {
                liveActivity.update(state: .init(trackTitle: "", artist: "",
                                                 currentLine: statusMessage, isPlaying: false))
            }
            schedulePauseDismissIfNeeded()
            syncSharedStore()
            return
        }

        statusMessage = "\(snap.title) — \(snap.artist)"

        let key = TitleNormalizer.canonicalTrackKey(title: snap.title, artist: snap.artist)
        let isNewTrack = key != lastLoadedTrackKey || previousImportKey != snap.importKey
        if isNewTrack {
            lastLoadedTrackKey = key
            lyricLoadTask?.cancel()
            translationTask?.cancel()
            // Immediately clear previous track's lyrics so Lock Screen & FullScreen never show stale lyrics
            lyrics = nil
            candidateLyrics = []
            activeLineIndex = nil
            isMarkedInstrumental = false

            lyricLoadTask = Task { [weak self] in
                await self?.loadLyricsForTrack(snap, trackKey: key)
            }
            if snap.source != .appleMusic {
                // A new song must not inherit the previous remote cover or its layout.
                applyArtwork(nil)
                loadRemoteArtworkIfNeeded(from: snap.artworkURLString)
            }
            if snap.source == .spotify {
                Task {
                    if let liked = await spotify.checkIsTrackLiked(trackID: snap.trackID),
                       self.snapshot?.importKey == snap.importKey {
                        self.isFavorite = liked
                        self.saveCurrentTrackPreference()
                    }
                }
            }
        }

        // Apply seeks and pauses before publishing the new snapshot.
        syncActiveLine()
        // Auto-show while playing and honor the configured pause timeout.
        if snap.isPlaying {
            cancelPauseDismissTimer()
            if liveActivityEnabled {
                pushLiveActivityUpdate(startIfNeeded: true)
            }
        } else {
            if liveActivityEnabled && liveActivity.isRunning {
                pushLiveActivityUpdate(startIfNeeded: false)
            }
            schedulePauseDismissIfNeeded()
        }

        if !isNewTrack {
            syncSharedStore()
        }
    }

    private func schedulePauseDismissIfNeeded() {
        guard liveActivityAutoCloseSeconds > 0 else { return }
        guard pauseDismissTask == nil else { return }
        let waitSec = UInt64(liveActivityAutoCloseSeconds)
        pauseDismissTask = Task { [weak self] in
            guard let self else { return }
            try? await Task.sleep(nanoseconds: waitSec * 1_000_000_000)
            guard !Task.isCancelled else { return }
            if self.snapshot?.isPlaying != true {
                self.stopLiveLyrics()
            }
            self.pauseDismissTask = nil
        }
    }

    private func cancelPauseDismissTimer() {
        pauseDismissTask?.cancel()
        pauseDismissTask = nil
    }

    private func loadLyricsForTrack(_ snap: PlaybackSnapshot, trackKey: String) async {
        guard !Task.isCancelled, snapshot?.importKey == snap.importKey else { return }
        let preference = fetchTrackPreference(trackKey: trackKey)
        trackOffsetMs = preference?.offsetMilliseconds ?? 0
        isFavorite = preference?.isFavorite ?? false
        guard !coverOnly(snap) else {
            syncSharedStore()
            pushLiveActivityUpdate(startIfNeeded: false)
            return
        }
        let match = LyricMatch(title: snap.title, artist: snap.artist, duration: snap.duration)
        if let data = fetchTrackPreference(trackKey: snap.importKey)?.cachedLyricsJSON,
           let document = try? JSONDecoder().decode(LyricsDocument.self, from: data) {
            applyImportedLyrics(document)
            return
        }
        if let pref = preference {
            isMarkedInstrumental = pref.isInstrumental

            if pref.isInstrumental {
                lyrics = LyricsDocument.instrumental(title: snap.title, artist: snap.artist, duration: snap.duration)
                syncSharedStore()
                pushLiveActivityUpdate(startIfNeeded: true)
                return
            }
            if let data = pref.cachedLyricsJSON,
               let cached = try? JSONDecoder().decode(LyricsDocument.self, from: data), match.verified(cached) {
                guard !Task.isCancelled, lastLoadedTrackKey == trackKey else { return }
                lyrics = cached
                tickSync()
                syncSharedStore()
                pushLiveActivityUpdate(startIfNeeded: true)
                // Backfill translation if previously cached without translation!
                triggerTranslationIfNeeded(for: cached, trackKey: trackKey)
                return
            }
        }

        let results = await fetcher.searchCandidates(
            title: snap.title,
            artist: snap.artist,
            album: snap.album,
            duration: snap.duration
        )
        guard !Task.isCancelled, lastLoadedTrackKey == trackKey else { return }
        guard snapshot?.importKey == snap.importKey, !coverOnly(snap) else { return }
        let candidates = match.filter(results)
        candidateLyrics = candidates
        lyrics = candidates.first
        tickSync()
        syncSharedStore()
        pushLiveActivityUpdate(startIfNeeded: true)
        if let first = candidates.first {
            triggerTranslationIfNeeded(for: first, trackKey: trackKey)
        }
    }

    private func triggerTranslationIfNeeded(for doc: LyricsDocument, trackKey: String) {
        guard showTranslation || (liveActivityEnabled && lockScreenShowTranslation),
              translator.needsTranslation(doc) else { return }
        translationTask?.cancel()
        translationTask = Task {
            let translated = await translator.translateToTraditionalChinese(doc)
            guard !Task.isCancelled, self.lastLoadedTrackKey == trackKey else { return }
            self.lyrics = translated
            self.saveCurrentTrackPreference(cachedDoc: translated)
            self.syncSharedStore()
            self.pushLiveActivityUpdate(startIfNeeded: true)
        }
    }

    private func startTicker() {
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                // Avoid 20 fps polling while only the lock screen is visible.
                let background = self?.inBackground == true
                try? await Task.sleep(nanoseconds: background ? 200_000_000 : 50_000_000)
                guard let self else { break }
                self.tickSync()
            }
        }
    }

    private func tickSync() {
        if selectedSource == .appleMusic {
            modeSyncTickCounter += 1
            if modeSyncTickCounter >= 4 {
                modeSyncTickCounter = 0
                appleMusic.pollBackgroundStateIfNeeded(currentSnapshot: snapshot)
            }
        }
        syncActiveLine()
    }

    private func syncActiveLine() {
        guard let snap = snapshot, let doc = lyrics, !doc.lines.isEmpty else { return }
        let newIndex = syncClock.activeLineIndex(
            in: doc,
            snapshot: snap,
            trackOffsetMs: trackOffsetMs + defaultLeadOffsetMs,
            routeOffsetMs: effectiveGlobalAndRouteOffsetMs
        )
        if newIndex != activeLineIndex {
            activeLineIndex = newIndex
            if pipController.isActive, let text = currentLineText {
                pipController.updateLyric(primaryText: text, secondaryText: currentTranslatedText)
            }
            if liveActivityEnabled {
                pushLiveActivityUpdate(startIfNeeded: snap.isPlaying)
            }
        }
    }

    private func pushLiveActivityUpdate(startIfNeeded: Bool) {
        guard liveActivityEnabled else { return }
        guard let snap = snapshot else { return }
        let current = currentLineText ?? (isMarkedInstrumental ? "純音樂欣賞中" : snap.title)
        let nextLineObj: LyricLine? = {
            guard let doc = lyrics else { return nil }
            if let idx = activeLineIndex {
                return doc.lines.indices.contains(idx + 1) ? doc.lines[idx + 1] : nil
            }
            return doc.lines.first
        }()
        let pos = snap.currentPosition(offsetMs: trackOffsetMs + effectiveGlobalAndRouteOffsetMs + defaultLeadOffsetMs)
        let progress = snap.duration > 0 ? min(1, max(0, pos / snap.duration)) : 0

        let line = activeLineIndex.flatMap { index -> LyricLine? in
            guard let lines = lyrics?.lines, lines.indices.contains(index) else { return nil }
            return lines[index]
        }
        // Keep the combined ActivityKit attributes + state below the 4 KB limit.
        func clipped(_ value: String?, bytes: Int = 320) -> String? {
            guard let value else { return nil }
            var result = ""
            var budget = bytes
            for glyph in value {
                // Reserve room for JSON escaping, including control characters.
                let count = glyph.unicodeScalars.reduce(0) { sum, scalar in
                    switch scalar.value {
                    case 0...31: return sum + 6
                    case 34, 47, 92: return sum + 2
                    default: return sum + scalar.utf8.count
                    }
                }
                guard count <= budget else { break }
                result.append(glyph)
                budget -= count
            }
            return result
        }
        let text = clipped(current, bytes: 480) ?? ""
        let includeTranslation = lockScreenShowTranslation
        var state = LyricActivityAttributes.ContentState(
            trackTitle: clipped(snap.title, bytes: 128) ?? "",
            artist: clipped(snap.artist, bytes: 96) ?? "",
            currentLine: text,
            translatedLine: includeTranslation ? clipped(line?.translatedText) : nil,
            nextLine: clipped(nextLineObj?.text),
            nextTranslatedLine: includeTranslation ? clipped(nextLineObj?.translatedText) : nil,
            isPlaying: snap.isPlaying,
            progress: progress,
            islandFontSize: lockFontSize,
            useArtworkColor: lockUseArtworkColor,
            showLockTranslation: lockScreenShowTranslation,
            tintHex: lockUseArtworkColor ? currentArtworkTintHex : nil
        )
        state.lineIndex = activeLineIndex
        state.compatibilityGlass = lockGlassCompatibility
        state.hideDynamicIsland = true
        if snap.isPlaying, let next = nextLineObj, next.startTime > pos {
            let offset = trackOffsetMs + effectiveGlobalAndRouteOffsetMs + defaultLeadOffsetMs
            state.nextLineDate = snap.trackStartDate.addingTimeInterval(next.startTime - offset / 1000)
            if let lines = lyrics?.lines {
                let upcoming = lines.dropFirst((activeLineIndex ?? -1) + 2).prefix(24)
                state.buffer(upcoming.map { item in
                    .init(delay: item.startTime - next.startTime,
                          text: clipped(item.text) ?? "",
                          translation: includeTranslation ? clipped(item.translatedText) : nil)
                })
            }
        }

        if startIfNeeded && snap.isPlaying && !liveActivity.isRunning {
            liveActivity.start(sourceName: snap.source.rawValue, initialState: state)
        } else {
            liveActivity.update(state: state)
        }
    }

    private func syncSharedStore() {
        SharedStore.saveState(
            snapshot: snapshot,
            lyrics: lyrics,
            totalOffsetMs: trackOffsetMs + effectiveGlobalAndRouteOffsetMs + defaultLeadOffsetMs,
            showTranslation: showTranslation
        )
    }

    // MARK: - SwiftData Persistence
    private func fetchTrackPreference(trackKey: String) -> TrackPreference? {
        guard let context = modelContext else { return nil }
        let descriptor = FetchDescriptor<TrackPreference>(
            predicate: #Predicate { $0.trackKey == trackKey }
        )
        return try? context.fetch(descriptor).first
    }

    private func saveCurrentTrackPreference(lockedID: String? = nil, cachedDoc: LyricsDocument? = nil) {
        guard let context = modelContext, let snap = snapshot else { return }
        let key = TitleNormalizer.canonicalTrackKey(title: snap.title, artist: snap.artist)
        let pref = fetchTrackPreference(trackKey: key) ?? TrackPreference(trackKey: key)
        pref.isInstrumental = isMarkedInstrumental
        pref.isFavorite = isFavorite
        pref.offsetMilliseconds = trackOffsetMs
        if let lockedID { pref.lockedLyricID = lockedID }
        if let cachedDoc, let data = try? JSONEncoder().encode(cachedDoc) {
            pref.cachedLyricsJSON = data
        }
        pref.updatedAt = Date()
        if pref.modelContext == nil {
            context.insert(pref)
        }
        try? context.save()
    }

    public var currentArtworkTintHex: String? {
        let ui = UIColor(artworkPalette.accent)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard ui.getRed(&r, green: &g, blue: &b, alpha: &a) else { return nil }
        return String(format: "#%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255))
    }
}

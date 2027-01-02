import Foundation
#if os(iOS)
import AVFoundation
#endif

/// Computes active lyric lines using Anchor Clock + Per-Audio-Route Offset + Per-Track Offset.
public final class SyncClockEngine: @unchecked Sendable {
    private let routeStoreKey = "lyricflow_audio_route_offsets_v1"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    // MARK: - Active Line Lookup (O(log N) binary search)
    public func activeLineIndex(
        in document: LyricsDocument,
        snapshot: PlaybackSnapshot,
        trackOffsetMs: Double = 0,
        routeOffsetMs: Double = 0,
        at date: Date = Date()
    ) -> Int? {
        guard !document.lines.isEmpty else { return nil }
        let totalOffset = trackOffsetMs + routeOffsetMs
        let position = snapshot.currentPosition(at: date) + totalOffset / 1000

        var low = 0
        var high = document.lines.count - 1
        var result: Int? = nil

        while low <= high {
            let mid = (low + high) / 2
            if document.lines[mid].startTime <= position {
                result = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return result
    }

    /// Wake on the next cue when it would fall between regular ticks.
    /// Use the unbounded anchor so that a negative user offset also delays the first cue.
    static func nextTick(document: LyricsDocument?, index: Int?, snapshot: PlaybackSnapshot?,
                         offsetMs: Double, now: Date = Date()) -> TimeInterval {
        let interval = 0.05
        let next = (index ?? -1) + 1
        guard let snapshot, snapshot.isPlaying, let document,
              document.lines.indices.contains(next) else { return interval }
        let remaining = document.lines[next].startTime - now.timeIntervalSince(snapshot.trackStartDate) - offsetMs / 1000
        guard remaining.isFinite else { return interval }
        return min(interval, max(0.001, remaining))
    }

    // MARK: - Automatic Audio Route Detection (CarPlay / AirPods / Speaker)
    public func currentAudioRoute() -> AudioRouteProfile {
        #if os(iOS)
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
        guard let output = outputs.first else {
            return loadRouteProfile(uid: "default_speaker", fallbackName: "iPhone 揚聲器")
        }
        let uid = "\(output.portType.rawValue)_\(output.uid)"
        let name: String
        switch output.portType {
        case .carAudio:
            name = "CarPlay (\(output.portName))"
        case .bluetoothA2DP, .bluetoothHFP, .bluetoothLE:
            name = "藍牙 (\(output.portName))"
        case .builtInSpeaker, .builtInReceiver:
            name = "iPhone 揚聲器"
        default:
            name = output.portName
        }
        return loadRouteProfile(uid: uid, fallbackName: name)
        #else
        return loadRouteProfile(uid: "mac_default", fallbackName: "Mac 音訊輸出")
        #endif
    }

    public func loadRouteProfile(uid: String, fallbackName: String) -> AudioRouteProfile {
        let all = loadAllRouteProfiles()
        if let existing = all[uid] {
            return existing
        }
        // Provide sensible default compensation for wireless CarPlay / Bluetooth
        let defaultMs: Double = uid.contains("CarAudio") ? -350 : 0
        return AudioRouteProfile(routeUID: uid, displayName: fallbackName, offsetMilliseconds: defaultMs)
    }

    public func saveRouteProfile(_ profile: AudioRouteProfile) {
        var all = loadAllRouteProfiles()
        all[profile.routeUID] = profile
        if let data = try? JSONEncoder().encode(all) {
            defaults.set(data, forKey: routeStoreKey)
        }
    }

    public func loadAllRouteProfiles() -> [String: AudioRouteProfile] {
        guard let data = defaults.data(forKey: routeStoreKey),
              let decoded = try? JSONDecoder().decode([String: AudioRouteProfile].self, from: data) else {
            return [:]
        }
        return decoded
    }
}

/// A scroll position is a single paragraph, but multiple voices can sing at
/// once. Index intervals once per document, including those crossing a seek.
struct VocalTimeline {
    private var boundaries: [Double] = []
    func nextWake(after time: Double) -> Double? {
        var low = 0, high = boundaries.count
        while low < high {
            let mid = (low + high) / 2
            if boundaries[mid] <= time { low = mid + 1 } else { high = mid }
        }
        guard low < boundaries.count else { return nil }
        return max(0.001, min(3600, boundaries[low] - time))
    }

    private var cues: [(line: LyricLine, latestEnd: TimeInterval)] = []

    init(_ document: LyricsDocument? = nil) {
        guard let document else { return }
        boundaries = document.vocalLines.flatMap { line in
            line.voice == nil ? [line.startTime] : [line.startTime, line.endTime]
        }.filter { $0.isFinite }.sorted()
        var latest = 0.0
        for line in document.vocalLines.filter({ $0.voice != nil }).sorted(by: { $0.startTime < $1.startTime }) {
            latest = max(latest, line.endTime)
            cues.append((line, latest))
        }
    }

    func activeIDs(at time: TimeInterval) -> Set<UUID> {
        var low = 0, high = cues.count
        while low < high {
            let mid = (low + high) / 2
            if cues[mid].line.startTime <= time { low = mid + 1 } else { high = mid }
        }
        var ids = Set<UUID>()
        while low > 0, cues[low - 1].latestEnd > time {
            low -= 1
            let line = cues[low].line
            if line.isSinging(at: time) { ids.insert(line.id) }
        }
        return ids
    }
}

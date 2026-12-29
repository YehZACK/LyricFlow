import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

/// Bridges playback state and lyrics between Main App and WidgetKit / ActivityKit Extensions.
public enum SharedStore {
    public static let appGroupID = "group.com.yehzack.lyricsflowz"

    public static var sharedDefaults: UserDefaults {
        UserDefaults(suiteName: appGroupID) ?? .standard
    }

    private static let snapshotKey = "shared_playback_snapshot_v1"
    private static let lyricsKey = "shared_lyrics_document_v1"
    private static let offsetKey = "shared_total_offset_ms_v1"
    private static let showTranslationKey = "shared_show_translation_v1"
    private static let artworkKey = "shared_artwork_thumb_v1"

    public static func saveState(
        snapshot: PlaybackSnapshot?,
        lyrics: LyricsDocument?,
        totalOffsetMs: Double,
        showTranslation: Bool
    ) {
        let encoder = JSONEncoder()
        if let snapshot, let data = try? encoder.encode(snapshot) {
            sharedDefaults.set(data, forKey: snapshotKey)
        } else {
            sharedDefaults.removeObject(forKey: snapshotKey)
        }

        if let lyrics, let data = try? encoder.encode(lyrics) {
            sharedDefaults.set(data, forKey: lyricsKey)
        } else {
            sharedDefaults.removeObject(forKey: lyricsKey)
        }

        sharedDefaults.set(totalOffsetMs, forKey: offsetKey)
        sharedDefaults.set(showTranslation, forKey: showTranslationKey)

        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    public static func loadSnapshot() -> PlaybackSnapshot? {
        guard let data = sharedDefaults.data(forKey: snapshotKey) else { return nil }
        return try? JSONDecoder().decode(PlaybackSnapshot.self, from: data)
    }

    public static func loadLyrics() -> LyricsDocument? {
        guard let data = sharedDefaults.data(forKey: lyricsKey) else { return nil }
        return try? JSONDecoder().decode(LyricsDocument.self, from: data)
    }

    public static func loadTotalOffsetMs() -> Double {
        sharedDefaults.double(forKey: offsetKey)
    }

    public static func loadShowTranslation() -> Bool {
        sharedDefaults.object(forKey: showTranslationKey) as? Bool ?? true
    }

    public static func saveArtworkData(_ data: Data?) {
        if let data {
            sharedDefaults.set(data, forKey: artworkKey)
        } else {
            sharedDefaults.removeObject(forKey: artworkKey)
        }
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    public static func loadArtworkData() -> Data? {
        sharedDefaults.data(forKey: artworkKey)
    }
}

import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

public enum SharedStore {
    public static let appGroupID = "group.com.yehzack.lyricsflowz"
    static let widgetKind = "LyricHomeWidget"

    public static var sharedDefaults: UserDefaults {
        UserDefaults(suiteName: appGroupID) ?? .standard
    }

    static var container: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID)
    }
    static let unavailable = "共享資料夾無法使用，請確認 App 與小工具的 App Groups 簽署。"

    // Atomic replacement prevents mixed snapshots, album covers and lyric files.
    static func read() -> WidgetPlayback? {
        guard let url = container?.appendingPathComponent("playback-v2.plist"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? PropertyListDecoder().decode(WidgetPlayback.self, from: data)
    }

    static func acknowledge(_ revision: UUID) {
        guard let file = container?.appendingPathComponent("widget-read.txt") else { return }
        try? Data(revision.uuidString.utf8).write(to: file, options: .atomic)
    }

    static func acknowledged(_ revision: UUID) -> Bool {
        guard let file = container?.appendingPathComponent("widget-read.txt") else { return false }
        return (try? Data(contentsOf: file)) == Data(revision.uuidString.utf8)
    }

    static func writeLiveArtwork(_ data: Data?) {
        guard let file = container?.appendingPathComponent("live-artwork.jpg") else { return }
        if let data {
            try? data.write(to: file, options: .atomic)
        } else {
            try? FileManager.default.removeItem(at: file)
        }
    }

    static func readLiveArtwork() -> Data? {
        guard let file = container?.appendingPathComponent("live-artwork.jpg") else { return nil }
        return try? Data(contentsOf: file)
    }

    @MainActor private(set) static var lastWrite: WidgetPlayback?
    @MainActor static func publish(_ state: WidgetPlayback, force: Bool = false) -> Bool {
        guard let url = container?.appendingPathComponent("playback-v2.plist") else { return false }
        if !force, let old = lastWrite, state.samePresentation(as: old) { return true }
        do {
            let data = try PropertyListEncoder().encode(state)
            try data.write(to: url, options: .atomic)
            lastWrite = state
            #if canImport(WidgetKit)
            WidgetCenter.shared.reloadTimelines(ofKind: widgetKind)
            #endif
            return true
        } catch { return false }
    }
}

import Foundation

extension PlaybackSnapshot {
    // Separate from the normalized artist::title cache. Live and studio edits can
    // have different timing. Shazam may supply a fresh UUID on each recognition.
    var importKey: String {
        let stableID = source == .shazam || trackID == "0" ? "" : trackID
        let parts = stableID.isEmpty ? [source.rawValue, artist, title, album] : [source.rawValue, stableID]
        return ImportedLyrics.prefix + parts.map { Data($0.utf8).base64EncodedString() }.joined(separator: ".")
    }
}

enum ImportedLyrics {
    enum Failure: LocalizedError {
        case trackChanged, storage

        var errorDescription: String? {
            switch self {
            case .trackChanged: return "播放曲目已變更。請回到原曲再試。"
            case .storage: return "無法儲存本機歌詞，請稍後再試。"
            }
        }
    }

    static let prefix = "import/"
    static func isSavedCopy(_ trackKey: String) -> Bool {
        trackKey.hasPrefix(prefix) && !trackKey.contains("::")
    }
}

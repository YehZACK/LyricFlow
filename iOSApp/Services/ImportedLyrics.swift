import Foundation

extension PlaybackSnapshot {
    // Case-sensitive service IDs are authoritative. The fallback keeps all
    // edition markers and distinguishes different albums and running times.
    private var persistentRecordingID: String? {
        let id = trackID.trimmingCharacters(in: .whitespacesAndNewlines)
        if !id.isEmpty, id != "0", source != .shazam || UUID(uuidString: id) == nil { return id }
        if source == .appleMusic, let storeID = storeID?.trimmingCharacters(in: .whitespacesAndNewlines),
           !storeID.isEmpty, storeID != "0" { return "store:" + storeID }
        return nil
    }

    private func identityText(_ value: String) -> String {
        value.precomposedStringWithCanonicalMapping.lowercased()
            .split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    var preferenceKey: String {
        var parts = [source.rawValue]
        if let id = persistentRecordingID {
            parts += ["id", id]
        } else {
            let seconds = duration.isFinite && duration > 0 ? String(duration.rounded()) : "?"
            parts += ["metadata", identityText(artist), identityText(title), identityText(album), seconds]
        }
        return "prefs/v2/" + parts.map { Data($0.utf8).base64EncodedString() }.joined(separator: ".")
    }

    // Also require provider verification at the point of migration. A loose
    // search-key match alone is never evidence of the particular recording.
    func matchesLegacyRecording(_ doc: LyricsDocument) -> Bool {
        duration > 0 && doc.duration > 0 && abs(duration - doc.duration) <= 1 &&
            !identityText(title).isEmpty && !identityText(artist).isEmpty &&
            identityText(title) == identityText(doc.trackTitle) &&
            identityText(artist) == identityText(doc.artist)
    }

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

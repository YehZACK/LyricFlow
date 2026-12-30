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
        case invalid, tooLarge, trackChanged, storage

        var errorDescription: String? {
            switch self {
            case .invalid: return "找不到有效的時間標記，請選擇有時間軸的 LRC 或 TTML 歌詞。"
            case .tooLarge: return "歌詞檔案超過 2 MB，請選擇較小的檔案。"
            case .trackChanged: return "播放曲目已變更。請在要匯入的歌曲播放時重新選擇檔案。"
            case .storage: return "無法儲存本機歌詞，請稍後再試。"
            }
        }
    }

    static let prefix = "import/"
    static func isSavedCopy(_ trackKey: String) -> Bool {
        trackKey.hasPrefix(prefix) && !trackKey.contains("::")
    }

    static let limit = 2 * 1024 * 1024

    static func read(_ url: URL, for track: PlaybackSnapshot) async throws -> LyricsDocument {
        #if os(iOS) || os(macOS)
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        #endif
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        let data = try file.read(upToCount: limit + 1) ?? Data()
        return try parse(data, extension: url.pathExtension, for: track)
    }

    static func parse(_ data: Data, extension ext: String, for track: PlaybackSnapshot) throws -> LyricsDocument {
        guard data.count <= limit else { throw Failure.tooLarge }
        let lines: [LyricLine]
        switch ext.lowercased() {
        case "ttml", "xml":
            lines = LyricsParser.parseTTML(data)
        case "lrc", "txt":
            let hasBOM = data.starts(with: [0xff, 0xfe]) || data.starts(with: [0xfe, 0xff])
            guard let text = String(data: data, encoding: hasBOM ? .utf16 : .utf8) else { throw Failure.invalid }
            lines = LyricsParser.parseLRC(text, defaultDuration: track.duration)
        default:
            throw Failure.invalid
        }
        guard !lines.isEmpty, lines.allSatisfy({ $0.startTime.isFinite && $0.startTime >= 0
            && $0.endTime.isFinite && $0.endTime > $0.startTime }) else { throw Failure.invalid }
        return LyricsDocument(id: "local_" + UUID().uuidString, trackTitle: track.title,
                              artist: track.artist, duration: track.duration,
                              sourceName: "本機歌詞（\(ext.uppercased())）", lines: lines, isSynced: true)
    }
}

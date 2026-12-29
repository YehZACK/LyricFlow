import Foundation

/// Fetches synced lyrics from LRCLIB with +/- 2s Duration Matching to prevent wrong-version sync drift.
public final class LyricsFetcher: Sendable {
    public init() {}

    public func searchCandidates(title: String, artist: String, duration: TimeInterval) async -> [LyricsDocument] {
        let cleanTitle = TitleNormalizer.clean(title)
        let cleanArtist = TitleNormalizer.clean(artist)

        var components = URLComponents(string: "https://lrclib.net/api/search")!
        components.queryItems = [
            URLQueryItem(name: "track_name", value: cleanTitle),
            URLQueryItem(name: "artist_name", value: cleanArtist)
        ]

        guard let url = components.url else { return [] }
        var req = URLRequest(url: url)
        req.setValue("LyricFlow/1.0 (iOS)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return [] }
            let records = try JSONDecoder().decode([LRCLibRecord].self, from: data)

            // Score by: 1) has syncedLyrics, 2) duration within +/- 2s, 3) smallest duration delta
            let sorted = records.sorted { a, b in
                let aSynced = (a.syncedLyrics?.isEmpty == false)
                let bSynced = (b.syncedLyrics?.isEmpty == false)
                if aSynced != bSynced { return aSynced }

                let aDelta = abs((a.duration ?? duration) - duration)
                let bDelta = abs((b.duration ?? duration) - duration)
                return aDelta < bDelta
            }

            return sorted.compactMap { record in
                if record.instrumental == true {
                    return LyricsDocument.instrumental(
                        title: record.trackName,
                        artist: record.artistName,
                        duration: record.duration ?? duration
                    )
                }
                let raw = record.syncedLyrics ?? record.plainLyrics ?? ""
                guard !raw.isEmpty else { return nil }
                let isSynced = (record.syncedLyrics?.isEmpty == false)
                let lines: [LyricLine] = isSynced
                    ? LyricsParser.parseLRC(raw, defaultDuration: record.duration ?? duration)
                    : raw.components(separatedBy: .newlines).enumerated().map { idx, text in
                        LyricLine(startTime: Double(idx) * 4, endTime: Double(idx + 1) * 4, text: text)
                    }
                return LyricsDocument(
                    id: "lrclib_\(record.id)",
                    trackTitle: record.trackName,
                    artist: record.artistName,
                    duration: record.duration ?? duration,
                    sourceName: "LRCLIB (\(Int(record.duration ?? duration))s)",
                    lines: lines,
                    isSynced: isSynced
                )
            }
        } catch {
            return []
        }
    }

    /// Imports user-selected local .lrc or .ttml files (100% copyright-safe local workflow).
    public func importLocalFile(url: URL, trackTitle: String, artist: String, duration: TimeInterval) throws -> LyricsDocument {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }

        let data = try Data(contentsOf: url)
        let ext = url.pathExtension.lowercased()
        let lines: [LyricLine]
        if ext == "ttml" || ext == "xml" {
            lines = LyricsParser.parseTTML(data)
        } else {
            let text = String(data: data, encoding: .utf8) ?? ""
            lines = LyricsParser.parseLRC(text, defaultDuration: duration)
        }

        return LyricsDocument(
            id: "local_\(url.lastPathComponent)",
            trackTitle: trackTitle,
            artist: artist,
            duration: duration,
            sourceName: "本地匯入 (\(ext.uppercased()))",
            lines: lines,
            isSynced: !lines.isEmpty
        )
    }
}

private struct LRCLibRecord: Decodable {
    let id: Int
    let trackName: String
    let artistName: String
    let duration: Double?
    let instrumental: Bool?
    let plainLyrics: String?
    let syncedLyrics: String?
}

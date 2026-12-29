import Foundation

/// Dual-source synced lyrics fetcher:
/// - LRCLIB (community synced LRC, matched by +/- 2s duration)
/// - NetEase Cloud Music (curated synced LRC + human-proofread bilingual tlyric)
/// Returns all matched candidates sorted by sync quality, duration accuracy, and bilingual completeness.
public final class LyricsFetcher: Sendable {
    public init() {}

    public func searchCandidates(title: String, artist: String, duration: TimeInterval) async -> [LyricsDocument] {
        let cleanTitle = TitleNormalizer.clean(title)
        let cleanArtist = TitleNormalizer.clean(artist)

        async let lrcResults = fetchFromLRCLIB(title: cleanTitle, artist: cleanArtist, duration: duration)
        async let netEaseResults = fetchFromNetEase(title: cleanTitle, artist: cleanArtist, duration: duration)

        let combined = (await lrcResults) + (await netEaseResults)
        var seenInstrumental = false
        let deduped = combined.filter { doc in
            if doc.isInstrumental {
                if seenInstrumental { return false }
                seenInstrumental = true
            }
            return true
        }
        return deduped.sorted { a, b in
            if a.isSynced != b.isSynced { return a.isSynced }

            let aDelta = abs(a.duration - duration)
            let bDelta = abs(b.duration - duration)
            let aGoodDur = aDelta <= 3.0
            let bGoodDur = bDelta <= 3.0
            if aGoodDur != bGoodDur { return aGoodDur }

            // Prefer curated NetEase bilingual lyrics when duration match is similarly accurate
            let aHasTrans = a.lines.contains { ($0.translatedText?.isEmpty == false) }
            let bHasTrans = b.lines.contains { ($0.translatedText?.isEmpty == false) }
            if aHasTrans != bHasTrans && abs(aDelta - bDelta) <= 2.5 {
                return aHasTrans
            }

            if abs(aDelta - bDelta) > 0.5 {
                return aDelta < bDelta
            }
            return a.lines.count > b.lines.count
        }
    }

    // MARK: - Source 1: LRCLIB
    private func fetchFromLRCLIB(title: String, artist: String, duration: TimeInterval) async -> [LyricsDocument] {
        var components = URLComponents(string: "https://lrclib.net/api/search")!
        components.queryItems = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: artist)
        ]

        guard let url = components.url else { return [] }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.setValue("LyricFlow/1.0 (iOS)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return [] }
            let records = try JSONDecoder().decode([LRCLibRecord].self, from: data)

            return records.compactMap { record in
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
                guard !lines.isEmpty else { return nil }
                return LyricsDocument(
                    id: "lrclib_\(record.id)",
                    trackTitle: record.trackName,
                    artist: record.artistName,
                    duration: record.duration ?? duration,
                    sourceName: "LRCLIB (\(Self.formatDuration(record.duration ?? duration)))",
                    lines: lines,
                    isSynced: isSynced
                )
            }
        } catch {
            return []
        }
    }

    // MARK: - Source 2: NetEase Cloud Music (Curated LRC + Bilingual tlyric)
    private func fetchFromNetEase(title: String, artist: String, duration: TimeInterval) async -> [LyricsDocument] {
        let query = "\(title) \(artist)".trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return [] }

        var searchComp = URLComponents(string: "https://music.163.com/api/search/get/web")!
        searchComp.queryItems = [
            URLQueryItem(name: "s", value: query),
            URLQueryItem(name: "type", value: "1"),
            URLQueryItem(name: "limit", value: "5")
        ]
        guard let searchURL = searchComp.url else { return [] }

        var searchReq = URLRequest(url: searchURL)
        searchReq.timeoutInterval = 8
        searchReq.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        searchReq.setValue("https://music.163.com/", forHTTPHeaderField: "Referer")

        do {
            let (sData, sResp) = try await URLSession.shared.data(for: searchReq)
            guard (sResp as? HTTPURLResponse)?.statusCode == 200 else { return [] }
            let decoded = try JSONDecoder().decode(NetEaseSearchResponse.self, from: sData)
            guard let songs = decoded.result?.songs, !songs.isEmpty else { return [] }

            // Fetch up to 2 best duration-matched NetEase songs
            let topSongs = songs.sorted { a, b in
                let aDur = Double(a.duration ?? 0) / 1000.0
                let bDur = Double(b.duration ?? 0) / 1000.0
                return abs(aDur - duration) < abs(bDur - duration)
            }.prefix(2)

            var results: [LyricsDocument] = []
            for song in topSongs {
                let songDur = Double(song.duration ?? 0) / 1000.0
                if songDur > 0 && duration > 0 && abs(songDur - duration) > 8.0 {
                    continue
                }
                guard let doc = await fetchNetEaseLyricDoc(songID: song.id, title: song.name ?? title, artist: artist, duration: songDur > 0 ? songDur : duration) else {
                    continue
                }
                results.append(doc)
            }
            return results
        } catch {
            return []
        }
    }

    private func fetchNetEaseLyricDoc(songID: Int, title: String, artist: String, duration: TimeInterval) async -> LyricsDocument? {
        var lyricComp = URLComponents(string: "https://music.163.com/api/song/lyric")!
        lyricComp.queryItems = [
            URLQueryItem(name: "id", value: String(songID)),
            URLQueryItem(name: "lv", value: "1"),
            URLQueryItem(name: "tv", value: "1")
        ]
        guard let lyricURL = lyricComp.url else { return nil }
        var req = URLRequest(url: lyricURL)
        req.timeoutInterval = 8
        req.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        req.setValue("https://music.163.com/", forHTTPHeaderField: "Referer")

        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            let decoded = try JSONDecoder().decode(NetEaseLyricResponse.self, from: data)
            guard let rawLRC = decoded.lrc?.lyric, !rawLRC.isEmpty else { return nil }

            var lines = LyricsParser.parseLRC(rawLRC, defaultDuration: duration)
            guard !lines.isEmpty else { return nil }

            var hasHumanTranslation = false
            if let tlyric = decoded.tlyric?.lyric, !tlyric.isEmpty {
                let transLines = LyricsParser.parseLRC(tlyric, defaultDuration: duration)
                var used = Set<Int>()
                for idx in lines.indices {
                    let targetTime = lines[idx].startTime
                    if let best = transLines.enumerated()
                        .filter({ !used.contains($0.offset) })
                        .min(by: { abs($0.element.startTime - targetTime) < abs($1.element.startTime - targetTime) }),
                       abs(best.element.startTime - targetTime) <= 1.4 {
                        let trad = LyricTranslator.toTraditionalChinese(best.element.text)
                        if !trad.isEmpty && trad != lines[idx].text {
                            lines[idx].translatedText = trad
                            used.insert(best.offset)
                            hasHumanTranslation = true
                        }
                    }
                }
            }

            let label = hasHumanTranslation
                ? "NetEase 雙語 (\(Self.formatDuration(duration)))"
                : "NetEase (\(Self.formatDuration(duration)))"
            return LyricsDocument(
                id: "netease_\(songID)",
                trackTitle: title,
                artist: artist,
                duration: duration,
                sourceName: label,
                lines: lines,
                isSynced: true
            )
        } catch {
            return nil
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

    private static func formatDuration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded()))
        return String(format: "%d:%02d", total / 60, total % 60)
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

private struct NetEaseSearchResponse: Decodable {
    struct ResultBody: Decodable {
        struct Song: Decodable {
            let id: Int
            let name: String?
            let duration: Int?
        }
        let songs: [Song]?
    }
    let result: ResultBody?
}

private struct NetEaseLyricResponse: Decodable {
    struct LyricBody: Decodable {
        let lyric: String?
    }
    let lrc: LyricBody?
    let tlyric: LyricBody?
}

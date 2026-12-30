import Foundation

/// Multi-source synced lyrics fetcher:
/// - Better Lyrics (cached Apple Music-style word-by-word TTML, works across Apple Music / Spotify / Shazam)
/// - Beautiful Lyrics (Spotify-authenticated syllable/line/static provider, active in Spotify mode)
/// - LRCLIB (community synced LRC, matched by +/- 3s duration)
/// - NetEase Cloud Music (curated synced LRC + human-proofread bilingual tlyric)
/// Returns all matched candidates sorted by sync quality, word-by-word timing, duration accuracy, and bilingual completeness.
public final class LyricsFetcher: Sendable {
    public init() {}

    public func searchCandidates(
        title: String,
        artist: String,
        album: String = "",
        duration: TimeInterval,
        spotifyTrackID: String? = nil,
        spotifyAccessToken: String? = nil
    ) async -> [LyricsDocument] {
        let cleanTitle = TitleNormalizer.clean(title)
        let cleanArtist = TitleNormalizer.clean(artist)
        let cleanAlbum = TitleNormalizer.clean(album)

        async let betterLyricsResults = fetchFromBetterLyricsTTML(
            title: cleanTitle,
            artist: cleanArtist,
            album: cleanAlbum,
            duration: duration
        )
        async let beautifulLyricsResults = fetchFromBeautifulLyrics(
            spotifyTrackID: spotifyTrackID,
            spotifyAccessToken: spotifyAccessToken,
            title: cleanTitle,
            artist: cleanArtist,
            duration: duration
        )
        async let lrcResults = fetchFromLRCLIB(title: cleanTitle, artist: cleanArtist, duration: duration)
        async let netEaseResults = fetchFromNetEase(title: cleanTitle, artist: cleanArtist, duration: duration)

        let combined = (await betterLyricsResults)
            + (await beautifulLyricsResults)
            + (await lrcResults)
            + (await netEaseResults)

        var seenInstrumental = false
        var seenIDs = Set<String>()
        let deduped = combined.filter { doc in
            if doc.isInstrumental {
                if seenInstrumental { return false }
                seenInstrumental = true
                return true
            }
            return seenIDs.insert(doc.id).inserted
        }

        return deduped.sorted { a, b in
            if a.isSynced != b.isSynced { return a.isSynced }

            let aDelta = abs(a.duration - duration)
            let bDelta = abs(b.duration - duration)
            let aGoodDur = duration <= 0 || aDelta <= 3.0
            let bGoodDur = duration <= 0 || bDelta <= 3.0
            if aGoodDur != bGoodDur { return aGoodDur }

            // Prefer true word/syllable-synced lyrics when duration match is accurate
            let aHasWords = a.lines.contains { !$0.words.isEmpty }
            let bHasWords = b.lines.contains { !$0.words.isEmpty }
            if aHasWords != bHasWords && abs(aDelta - bDelta) <= 2.5 {
                return aHasWords
            }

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

    // MARK: - Source 1: Better Lyrics (Public Cached Word-by-Word TTML)
    private func fetchFromBetterLyricsTTML(
        title: String,
        artist: String,
        album: String,
        duration: TimeInterval
    ) async -> [LyricsDocument] {
        guard !title.isEmpty, !artist.isEmpty else { return [] }

        var comp = URLComponents(string: "https://lyrics-api.boidu.dev/getLyrics")!
        var items = [
            URLQueryItem(name: "s", value: title),
            URLQueryItem(name: "a", value: artist)
        ]
        if !album.isEmpty {
            items.append(URLQueryItem(name: "al", value: album))
        }
        if duration > 0 {
            items.append(URLQueryItem(name: "d", value: String(Int(duration.rounded()))))
        }
        comp.queryItems = items

        guard let url = comp.url else { return [] }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.setValue("LyricsFlowZ/1.5.2 (iOS)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return [] }
            let decoded = try JSONDecoder().decode(BetterLyricsResponse.self, from: data)
            guard let ttml = decoded.ttml,
                  !ttml.isEmpty,
                  let ttmlData = ttml.data(using: .utf8)
            else { return [] }

            let lines = LyricsParser.parseTTML(ttmlData)
            guard !lines.isEmpty else { return [] }

            let hasWordSync = lines.contains { !$0.words.isEmpty }
            let durLabel = duration > 0 ? " (\(Self.formatDuration(duration)))" : ""
            return [
                LyricsDocument(
                    id: "betterlyrics_\(TitleNormalizer.canonicalTrackKey(title: title, artist: artist))",
                    trackTitle: title,
                    artist: artist,
                    duration: duration,
                    sourceName: (hasWordSync ? "Better Lyrics 逐字" : "Better Lyrics TTML") + durLabel,
                    lines: lines,
                    isSynced: true
                )
            ]
        } catch {
            return []
        }
    }

    // MARK: - Source 2: Beautiful Lyrics (Spotify Track ID + Bearer Token)
    private func fetchFromBeautifulLyrics(
        spotifyTrackID: String?,
        spotifyAccessToken: String?,
        title: String,
        artist: String,
        duration: TimeInterval
    ) async -> [LyricsDocument] {
        guard let trackID = spotifyTrackID, !trackID.isEmpty,
              let token = spotifyAccessToken, !token.isEmpty,
              let encodedID = trackID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let url = URL(string: "https://beautiful-lyrics.socalifornian.live/lyrics/\(encodedID)")
        else { return [] }

        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = 8
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse,
                  (200...299).contains(http.statusCode),
                  !data.isEmpty
            else { return [] }

            let payload = try JSONDecoder().decode(BeautifulLyricsResponse.self, from: data)
            let lines = Self.convertBeautifulLyrics(payload, fallbackDuration: duration)
            guard !lines.isEmpty else { return [] }

            let isSynced = payload.type != "Static"
            let label = payload.type == "Syllable"
                ? "Beautiful Lyrics 逐字"
                : (isSynced ? "Beautiful Lyrics" : "Beautiful Lyrics 純文字")

            return [
                LyricsDocument(
                    id: "bl_\(trackID)",
                    trackTitle: title,
                    artist: artist,
                    duration: duration,
                    sourceName: label,
                    lines: lines,
                    isSynced: isSynced
                )
            ]
        } catch {
            return []
        }
    }

    private static func convertBeautifulLyrics(
        _ payload: BeautifulLyricsResponse,
        fallbackDuration: TimeInterval
    ) -> [LyricLine] {
        switch payload.type {
        case "Syllable":
            return (payload.content ?? []).compactMap { item -> LyricLine? in
                guard item.type == "Vocal", let lead = item.lead else { return nil }
                let syllables = lead.syllables ?? []
                var fullText = ""
                var words: [LyricWord] = []

                for (index, syl) in syllables.enumerated() {
                    let isLast = index == syllables.count - 1
                    let needsSpace = !(syl.isPartOfWord ?? false) && !isLast
                    let piece = syl.text + (needsSpace ? " " : "")
                    fullText += piece
                    words.append(LyricWord(startTime: syl.startTime, endTime: syl.endTime, text: piece))
                }

                let trimmed = fullText.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { return nil }
                return LyricLine(
                    startTime: lead.startTime,
                    endTime: max(lead.endTime, lead.startTime + 0.3),
                    text: trimmed,
                    words: words
                )
            }

        case "Line":
            return (payload.content ?? []).compactMap { item -> LyricLine? in
                guard let text = item.text?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !text.isEmpty,
                      let start = item.startTime
                else { return nil }
                let end = item.endTime ?? (start + 4.0)
                return LyricLine(startTime: start, endTime: max(end, start + 0.3), text: text)
            }

        case "Static":
            return (payload.lines ?? []).enumerated().compactMap { idx, item -> LyricLine? in
                let text = item.text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else { return nil }
                let start = Double(idx) * 4.0
                return LyricLine(
                    startTime: start,
                    endTime: min(start + 4.0, max(fallbackDuration, start + 4.0)),
                    text: text
                )
            }

        default:
            return []
        }
    }

    // MARK: - Source 3: LRCLIB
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

    // MARK: - Source 4: NetEase Cloud Music (Curated LRC + Bilingual tlyric)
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

    private static func formatDuration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded()))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

private struct BetterLyricsResponse: Decodable {
    let ttml: String?
}

private struct BeautifulLyricsResponse: Decodable {
    let type: String?
    let content: [BeautifulLyricsContentItem]?
    let lines: [BeautifulLyricsStaticLine]?

    enum CodingKeys: String, CodingKey {
        case type = "Type"
        case content = "Content"
        case lines = "Lines"
    }
}

private struct BeautifulLyricsContentItem: Decodable {
    let type: String?
    let lead: BeautifulLyricsVocalGroup?
    let startTime: Double?
    let endTime: Double?
    let text: String?

    enum CodingKeys: String, CodingKey {
        case type = "Type"
        case lead = "Lead"
        case startTime = "StartTime"
        case endTime = "EndTime"
        case text = "Text"
    }
}

private struct BeautifulLyricsVocalGroup: Decodable {
    let startTime: Double
    let endTime: Double
    let syllables: [BeautifulLyricsSyllable]?

    enum CodingKeys: String, CodingKey {
        case startTime = "StartTime"
        case endTime = "EndTime"
        case syllables = "Syllables"
    }
}

private struct BeautifulLyricsSyllable: Decodable {
    let text: String
    let startTime: Double
    let endTime: Double
    let isPartOfWord: Bool?

    enum CodingKeys: String, CodingKey {
        case text = "Text"
        case startTime = "StartTime"
        case endTime = "EndTime"
        case isPartOfWord = "IsPartOfWord"
    }
}

private struct BeautifulLyricsStaticLine: Decodable {
    let text: String

    enum CodingKeys: String, CodingKey {
        case text = "Text"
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

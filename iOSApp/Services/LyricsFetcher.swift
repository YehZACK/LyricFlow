import Foundation

/// Multi-source synced lyrics fetcher:
/// - Better Lyrics (cached Apple Music-style word-by-word TTML, works across Apple Music / Spotify / Shazam)
/// - Beautiful Lyrics (Spotify-authenticated syllable/line/static provider, active in Spotify mode)
/// - LRCLIB (community synced LRC with parenthetical-stripped & duration-verified cross-script fallback)
/// - NetEase Cloud Music (curated synced LRC + human-proofread bilingual tlyric with Simplified Chinese fallback)
/// - iTunes Search international metadata resolver (US/JP) when localized Taiwan artist/title names miss primary queries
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
        let baseTitle = Self.stripAllParentheticals(cleanTitle)
        let primaryArtist = Self.extractPrimaryArtist(cleanArtist)

        // Round 1: query all sources concurrently with normalized + cross-script fallbacks
        async let betterLyricsResults = fetchFromBetterLyricsTTML(
            title: cleanTitle,
            baseTitle: baseTitle,
            artist: cleanArtist,
            primaryArtist: primaryArtist,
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
        async let lrcResults = fetchFromLRCLIB(
            title: cleanTitle,
            baseTitle: baseTitle,
            artist: cleanArtist,
            primaryArtist: primaryArtist,
            duration: duration
        )
        async let netEaseResults = fetchFromNetEase(
            title: cleanTitle,
            baseTitle: baseTitle,
            artist: cleanArtist,
            primaryArtist: primaryArtist,
            duration: duration
        )

        var combined = (await betterLyricsResults)
            + (await beautifulLyricsResults)
            + (await lrcResults)
            + (await netEaseResults)

        // Round 2: if no duration-matched synced lyrics found (common for Japanese/Korean/localized Taiwan artist names),
        // resolve international (US/JP) track & artist names via Apple iTunes Search and retry.
        let hasGoodSynced = combined.contains { doc in
            doc.isSynced && !doc.lines.isEmpty && (duration <= 0 || abs(doc.duration - duration) <= 4.0)
        }
        if !hasGoodSynced {
            let alternates = await resolveAlternateMetadata(
                title: baseTitle.isEmpty ? cleanTitle : baseTitle,
                artist: primaryArtist.isEmpty ? cleanArtist : primaryArtist,
                duration: duration
            )
            for alt in alternates.prefix(2) {
                let altTitle = TitleNormalizer.clean(alt.title)
                let altBase = Self.stripAllParentheticals(altTitle)
                let altArtist = TitleNormalizer.clean(alt.artist)
                let altPrimary = Self.extractPrimaryArtist(altArtist)

                async let altBetter = fetchFromBetterLyricsTTML(
                    title: altTitle,
                    baseTitle: altBase,
                    artist: altArtist,
                    primaryArtist: altPrimary,
                    album: "",
                    duration: duration
                )
                async let altLRC = fetchFromLRCLIB(
                    title: altTitle,
                    baseTitle: altBase,
                    artist: altArtist,
                    primaryArtist: altPrimary,
                    duration: duration
                )
                async let altNetEase = fetchFromNetEase(
                    title: altTitle,
                    baseTitle: altBase,
                    artist: altArtist,
                    primaryArtist: altPrimary,
                    duration: duration
                )

                let round2 = (await altBetter) + (await altLRC) + (await altNetEase)
                combined.append(contentsOf: round2)
                if round2.contains(where: { $0.isSynced && !$0.lines.isEmpty }) {
                    break
                }
            }
        }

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
        baseTitle: String,
        artist: String,
        primaryArtist: String,
        album: String,
        duration: TimeInterval
    ) async -> [LyricsDocument] {
        guard !title.isEmpty, !artist.isEmpty else { return [] }

        if let hit = await queryBetterLyrics(title: title, artist: artist, album: album, duration: duration) {
            return [hit]
        }
        if (baseTitle != title || primaryArtist != artist), !baseTitle.isEmpty, !primaryArtist.isEmpty {
            if let hit = await queryBetterLyrics(title: baseTitle, artist: primaryArtist, album: "", duration: duration) {
                return [hit]
            }
        }
        return []
    }

    private func queryBetterLyrics(
        title: String,
        artist: String,
        album: String,
        duration: TimeInterval
    ) async -> LyricsDocument? {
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

        guard let url = comp.url else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 7
        req.setValue("AurisMUSIC/2.0.12 (iOS)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            NetworkTelemetryMonitor.recordBytes(data.count)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            let decoded = try JSONDecoder().decode(BetterLyricsResponse.self, from: data)
            guard let ttml = decoded.ttml,
                  !ttml.isEmpty,
                  let ttmlData = ttml.data(using: .utf8)
            else { return nil }

            let lines = LyricsParser.parseTTML(ttmlData)
            guard !lines.isEmpty else { return nil }

            let hasWordSync = lines.contains { !$0.words.isEmpty }
            let durLabel = duration > 0 ? " (\(Self.formatDuration(duration)))" : ""
            return LyricsDocument(
                id: "betterlyrics_\(TitleNormalizer.canonicalTrackKey(title: title, artist: artist))",
                trackTitle: title,
                artist: artist,
                duration: duration,
                sourceName: (hasWordSync ? "Better Lyrics 逐字" : "Better Lyrics TTML") + durLabel,
                lines: lines,
                isSynced: true
            )
        } catch {
            return nil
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
            NetworkTelemetryMonitor.recordBytes(data.count)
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

    // MARK: - Source 3: LRCLIB (with cross-script & duration-verified fallbacks)
    private func fetchFromLRCLIB(
        title: String,
        baseTitle: String,
        artist: String,
        primaryArtist: String,
        duration: TimeInterval
    ) async -> [LyricsDocument] {
        var results = await queryLRCLIB(
            queryItems: [
                URLQueryItem(name: "track_name", value: title),
                URLQueryItem(name: "artist_name", value: artist)
            ],
            targetDuration: duration,
            strictDurationTolerance: nil
        )

        let hasSyncedMatch = results.contains { $0.isSynced && (duration <= 0 || abs($0.duration - duration) <= 4.0) }
        if !hasSyncedMatch && (baseTitle != title || primaryArtist != artist), !baseTitle.isEmpty {
            let fallback1 = await queryLRCLIB(
                queryItems: [
                    URLQueryItem(name: "track_name", value: baseTitle),
                    URLQueryItem(name: "artist_name", value: primaryArtist)
                ],
                targetDuration: duration,
                strictDurationTolerance: nil
            )
            results.append(contentsOf: fallback1)
        }

        // Cross-script fallback (e.g. "藤井風" vs "Fujii Kaze", "防彈少年團" vs "BTS"):
        // query by title only and strictly verify duration within +/- 3.5s
        let stillNoSynced = !results.contains { $0.isSynced && (duration <= 0 || abs($0.duration - duration) <= 4.0) }
        if stillNoSynced {
            let titleQuery = baseTitle.isEmpty ? title : baseTitle
            if !titleQuery.isEmpty {
                let fallback2 = await queryLRCLIB(
                    queryItems: [URLQueryItem(name: "q", value: titleQuery)],
                    targetDuration: duration,
                    strictDurationTolerance: duration > 0 ? 3.5 : nil
                )
                results.append(contentsOf: fallback2)
            }
        }

        return results
    }

    private func queryLRCLIB(
        queryItems: [URLQueryItem],
        targetDuration: TimeInterval,
        strictDurationTolerance: TimeInterval?
    ) async -> [LyricsDocument] {
        var components = URLComponents(string: "https://lrclib.net/api/search")!
        components.queryItems = queryItems

        guard let url = components.url else { return [] }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.setValue("AurisMUSIC/2.0.12 (iOS)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            NetworkTelemetryMonitor.recordBytes(data.count)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return [] }
            let records = try JSONDecoder().decode([LRCLibRecord].self, from: data)

            return records.compactMap { record in
                let recDur = record.duration ?? targetDuration
                if let tol = strictDurationTolerance, targetDuration > 0 {
                    guard let d = record.duration, abs(d - targetDuration) <= tol else { return nil }
                }
                if record.instrumental == true {
                    return LyricsDocument.instrumental(
                        title: record.trackName,
                        artist: record.artistName,
                        duration: recDur
                    )
                }
                let raw = record.syncedLyrics ?? record.plainLyrics ?? ""
                guard !raw.isEmpty else { return nil }
                let isSynced = (record.syncedLyrics?.isEmpty == false)
                let lines: [LyricLine] = isSynced
                    ? LyricsParser.parseLRC(raw, defaultDuration: recDur)
                    : raw.components(separatedBy: .newlines).enumerated().map { idx, text in
                        LyricLine(startTime: Double(idx) * 4, endTime: Double(idx + 1) * 4, text: text)
                    }
                guard !lines.isEmpty else { return nil }
                return LyricsDocument(
                    id: "lrclib_\(record.id)",
                    trackTitle: record.trackName,
                    artist: record.artistName,
                    duration: recDur,
                    sourceName: "LRCLIB (\(Self.formatDuration(recDur)))",
                    lines: lines,
                    isSynced: isSynced
                )
            }
        } catch {
            return []
        }
    }

    // MARK: - Source 4: NetEase Cloud Music (Curated LRC + Bilingual tlyric + Simplified Chinese fallbacks)
    private func fetchFromNetEase(
        title: String,
        baseTitle: String,
        artist: String,
        primaryArtist: String,
        duration: TimeInterval
    ) async -> [LyricsDocument] {
        let simpTitle = Self.toSimplifiedChinese(title)
        let simpBase = Self.toSimplifiedChinese(baseTitle)
        let simpArtist = Self.toSimplifiedChinese(artist)
        let simpPrimary = Self.toSimplifiedChinese(primaryArtist)

        var queries: [(query: String, maxDurationDelta: TimeInterval)] = []
        let q1 = "\(simpTitle) \(simpArtist)".trimmingCharacters(in: .whitespaces)
        if !q1.isEmpty { queries.append((q1, 8.0)) }

        let q2 = "\(simpBase) \(simpPrimary)".trimmingCharacters(in: .whitespaces)
        if !q2.isEmpty && q2 != q1 { queries.append((q2, 8.0)) }

        if !simpBase.isEmpty && simpBase != q1 && simpBase != q2 {
            queries.append((simpBase, 3.5))
        }

        for item in queries {
            let docs = await queryNetEase(
                searchTerm: item.query,
                fallbackTitle: title,
                fallbackArtist: artist,
                duration: duration,
                maxDurationDelta: item.maxDurationDelta
            )
            if !docs.isEmpty {
                return docs
            }
        }
        return []
    }

    private func queryNetEase(
        searchTerm: String,
        fallbackTitle: String,
        fallbackArtist: String,
        duration: TimeInterval,
        maxDurationDelta: TimeInterval
    ) async -> [LyricsDocument] {
        guard !searchTerm.isEmpty else { return [] }

        var searchComp = URLComponents(string: "https://music.163.com/api/search/get/web")!
        searchComp.queryItems = [
            URLQueryItem(name: "s", value: searchTerm),
            URLQueryItem(name: "type", value: "1"),
            URLQueryItem(name: "limit", value: "6")
        ]
        guard let searchURL = searchComp.url else { return [] }

        var searchReq = URLRequest(url: searchURL)
        searchReq.timeoutInterval = 8
        searchReq.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        searchReq.setValue("https://music.163.com/", forHTTPHeaderField: "Referer")

        do {
            let (sData, sResp) = try await URLSession.shared.data(for: searchReq)
            NetworkTelemetryMonitor.recordBytes(sData.count)
            guard (sResp as? HTTPURLResponse)?.statusCode == 200 else { return [] }
            let decoded = try JSONDecoder().decode(NetEaseSearchResponse.self, from: sData)
            guard let songs = decoded.result?.songs, !songs.isEmpty else { return [] }

            let topSongs = songs.sorted { a, b in
                let aDur = Double(a.duration ?? 0) / 1000.0
                let bDur = Double(b.duration ?? 0) / 1000.0
                return abs(aDur - duration) < abs(bDur - duration)
            }.prefix(2)

            var results: [LyricsDocument] = []
            for song in topSongs {
                let songDur = Double(song.duration ?? 0) / 1000.0
                if songDur > 0 && duration > 0 && abs(songDur - duration) > maxDurationDelta {
                    continue
                }
                guard let doc = await fetchNetEaseLyricDoc(
                    songID: song.id,
                    title: song.name ?? fallbackTitle,
                    artist: fallbackArtist,
                    duration: songDur > 0 ? songDur : duration
                ) else {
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
            NetworkTelemetryMonitor.recordBytes(data.count)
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

    // MARK: - Cross-Locale Metadata Resolver (iTunes Search US & JP)
    private struct AlternateTrackMeta: Hashable {
        let title: String
        let artist: String
    }

    private func resolveAlternateMetadata(
        title: String,
        artist: String,
        duration: TimeInterval
    ) async -> [AlternateTrackMeta] {
        let term = "\(title) \(artist)".trimmingCharacters(in: .whitespaces)
        guard !term.isEmpty else { return [] }

        async let usHits = queryITunes(term: term, country: "US", duration: duration)
        async let jpHits = queryITunes(term: term, country: "JP", duration: duration)
        async let krHits = queryITunes(term: term, country: "KR", duration: duration)

        let raw = (await usHits) + (await jpHits) + (await krHits)
        var seen = Set<String>()
        let originalKey = TitleNormalizer.canonicalTrackKey(title: title, artist: artist)
        seen.insert(originalKey)

        var out: [AlternateTrackMeta] = []
        for item in raw {
            let k = TitleNormalizer.canonicalTrackKey(title: item.title, artist: item.artist)
            if seen.insert(k).inserted {
                out.append(item)
            }
        }
        return out
    }

    private func queryITunes(term: String, country: String, duration: TimeInterval) async -> [AlternateTrackMeta] {
        var comp = URLComponents(string: "https://itunes.apple.com/search")!
        comp.queryItems = [
            URLQueryItem(name: "term", value: term),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "country", value: country),
            URLQueryItem(name: "limit", value: "5")
        ]
        guard let url = comp.url else { return [] }
        var req = URLRequest(url: url)
        req.timeoutInterval = 6

        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            NetworkTelemetryMonitor.recordBytes(data.count)
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else { return [] }
            let decoded = try JSONDecoder().decode(ITunesSearchResponse.self, from: data)
            return decoded.results.compactMap { item in
                guard let name = item.trackName, !name.isEmpty,
                      let art = item.artistName, !art.isEmpty
                else { return nil }
                if duration > 0, let ms = item.trackTimeMillis {
                    let dur = Double(ms) / 1000.0
                    guard abs(dur - duration) <= 3.5 else { return nil }
                }
                return AlternateTrackMeta(title: name, artist: art)
            }
        } catch {
            return []
        }
    }

    // MARK: - Normalization Helpers
    private static func stripAllParentheticals(_ input: String) -> String {
        let pattern = #"\s*[\(\（\[\【][^\)\）\]\】]*[\)\）\]\】]"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return input }
        let range = NSRange(input.startIndex..<input.endIndex, in: input)
        let stripped = regex.stringByReplacingMatches(in: input, options: [], range: range, withTemplate: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return stripped.isEmpty ? input : stripped
    }

    private static func extractPrimaryArtist(_ artist: String) -> String {
        let separators = [" & ", "、", " x ", " X ", " × ", ", ", " / ", " feat. ", " ft. ", " with "]
        var primary = artist
        for sep in separators {
            if let range = primary.range(of: sep, options: .caseInsensitive) {
                primary = String(primary[..<range.lowerBound])
            }
        }
        let trimmed = primary.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? artist : trimmed
    }

    private static func toSimplifiedChinese(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        return trimmed.applyingTransform(StringTransform("Hant-Hans"), reverse: false) ?? trimmed
    }

    private static func formatDuration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded()))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

private struct ITunesSearchResponse: Decodable {
    struct Item: Decodable {
        let trackName: String?
        let artistName: String?
        let trackTimeMillis: Int?
    }
    let results: [Item]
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

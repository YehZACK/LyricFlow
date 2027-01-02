import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public final class LyricsFetcher: Sendable {
    public init() {}

    public func searchCandidates(title: String, artist: String, album: String = "",
                                 duration: TimeInterval, spotifyID: String? = nil) async -> [LyricsDocument] {
        guard duration.isFinite, duration > 0, !title.isEmpty, !artist.isEmpty else { return [] }
        let match = LyricMatch(title: title, artist: artist, duration: duration, album: album)
        var results = await round(title, artist, album, duration, spotifyID: spotifyID, retry: false)
        // Only a verified result can suppress a localized lookup.
        if !Task.isCancelled && !results.contains(where: { abs($0.duration - duration) <= 1 }) {
            let alternates = await resolveAlternateMetadata(title: LyricMatch.base(title), artist: artist, duration: duration)
            for alt in alternates.prefix(2) where !Task.isCancelled {
                let hits = await round(alt.title, alt.artist, "", duration, spotifyID: nil, retry: true)
                for doc in hits {
                    results.append(LyricsDocument(id: "verified_catalog_\(alt.id)_\(doc.id)",
                        trackTitle: title, artist: artist, duration: doc.duration, releaseAlbum: doc.releaseAlbum, sourceName: doc.sourceName,
                        lines: doc.lines, isSynced: true))
                }
                if !hits.isEmpty { break }
            }
        }
        guard !Task.isCancelled else { return [] }
        return Self.ranked(results.filter(match.verified), duration: duration, album: album).map { result in
            var verified = result
            verified.timingRevision = LyricMatch.revision
            return verified
        }
    }

    private func round(_ title: String, _ artist: String, _ album: String, _ duration: Double,
                       spotifyID: String?, retry: Bool) async -> [LyricsDocument] {
        let clean = LyricMatch.base(title)
        let primary = Self.extractPrimaryArtist(artist)
        let match = LyricMatch(title: title, artist: artist, duration: duration, album: album)
        let service = RegionalLyrics(title: clean, artist: artist, duration: duration, album: album)
        return await withTaskGroup(of: [LyricsDocument]?.self) { group in
            group.addTask { await self.fetchFromBetterLyricsTTML(title: clean, baseTitle: clean,
                artist: artist, primaryArtist: primary, album: album, duration: duration) }
            group.addTask { await self.fetchFromLRCLIB(title: clean, baseTitle: title, album: album,
                artist: artist, primaryArtist: primary, duration: duration) }
            group.addTask { await self.fetchFromNetEase(title: clean, baseTitle: clean,
                artist: artist, primaryArtist: primary, duration: duration) }
            group.addTask { await service.qq() }
            group.addTask { await service.kugou() }
            if !retry {
                group.addTask { await service.kuwo() }
                if let spotifyID { group.addTask { await service.beautiful(spotifyID) } }
            }
            // Bound slow providers. After a strong match allow a short grace period for word timing.
            group.addTask { try? await Task.sleep(for: .seconds(7)); return nil }
            var pending = retry ? 5 : (spotifyID == nil ? 6 : 7)
            var grace = false
            var all: [LyricsDocument] = []
            for await batch in group {
                guard let batch, !Task.isCancelled else { break }
                pending -= 1
                all += batch
                if pending == 0 { break }
                if !grace && batch.contains(where: { match.verified($0) && abs($0.duration - duration) <= 1 }) {
                    grace = true
                    group.addTask { try? await Task.sleep(for: .milliseconds(1200)); return nil }
                }
            }
            group.cancelAll()
            let valid = match.filter(all)
            var docs = valid.filter(match.verified)
            let references = docs
            for timed in valid where timed.id.hasPrefix("betterlyrics_") {
                // Match.filter confirmed full text. Never rank an echoed query duration as exact.
                let timeline = LyricMatch.Anchors(timed)
                guard let ref = references.filter({ timeline.agrees(with: LyricMatch.Anchors($0)) })
                    .min(by: { abs($0.duration - duration) < abs($1.duration - duration) }) else { continue }
                docs.append(LyricsDocument(id: "verified_aligned_" + ref.id, trackTitle: ref.trackTitle,
                    artist: ref.artist, duration: ref.duration, releaseAlbum: ref.releaseAlbum, sourceName: timed.sourceName,
                    lines: timed.lines, isSynced: true))
            }
            return docs
        }
    }

    static func ranked(_ docs: [LyricsDocument], duration: Double, album: String = "") -> [LyricsDocument] {
        let anchors = docs.map(LyricMatch.Anchors.init)
        // An aligned copy must never vote for its own reference. Count support
        // once per provider, not per duplicate search result.
        func score(_ index: Int) -> (Int, Int, Double, Int, Int, String) {
            let doc = docs[index]
            var providers = Set<String>()
            for j in docs.indices where !docs[j].id.contains("verified_aligned_") {
                if anchors[index].agrees(with: anchors[j]), let source = docs[j].id.split(separator: "_").dropFirst().first {
                    providers.insert(String(source))
                }
            }
            let words = doc.lines.contains { $0.hasWordTiming }
            let bilingual = doc.vocalLines.contains { $0.translatedText?.isEmpty == false }
            let roles = doc.lines.contains { $0.companions != nil || $0.voice?.agent != nil || $0.voice?.background == true }
            let quality = (words ? 0 : 4) + (roles ? 0 : 2) + (bilingual ? 0 : 1)
            return (LyricMatch.albumRank(doc, requested: album), -providers.count,
                    abs(doc.duration - duration), quality, -doc.lines.count, doc.id)
        }
        let scores = docs.indices.map(score)
        var seen = Set<String>()
        var sorted = docs.indices.sorted { scores[$0] < scores[$1] }.map { docs[$0] }.filter { seen.insert($0.id).inserted }
        if var top = sorted.first, !top.isChineseSong,
           let donor = sorted.dropFirst().first(where: { doc in
               doc.vocalLines.contains { $0.translatedText != nil } && LyricMatch.sameBody(doc, top)
           }) {
            let donors = donor.vocalLines
            var values: [UUID: String] = [:]
            for line in top.vocalLines where line.translatedText == nil {
                if let other = donors.first(where: {
                    abs($0.startTime - line.startTime) < 0.8 && $0.text == line.text
                }) { values[line.id] = other.translatedText }
            }
            top = top.updatingTranslations(values)
            sorted[0] = top
        }
        return sorted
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
        req.timeoutInterval = 3
        req.setValue("AurisMUSIC/2.0.26 (iOS)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await MetadataDownloads.session.data(for: req)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            let decoded = try JSONDecoder().decode(BetterLyricsResponse.self, from: data)
            guard let ttml = decoded.ttml,
                  !ttml.isEmpty,
                  let ttmlData = ttml.data(using: .utf8)
            else { return nil }

            let lines = LyricsParser.parseTTML(ttmlData)
            guard !lines.isEmpty else { return nil }

            let hasWordSync = lines.contains { $0.hasWordTiming }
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

    // MARK: - Source 2: LRCLIB (with cross-script & duration-verified fallbacks)
    private func fetchFromLRCLIB(
        title: String,
        baseTitle: String,
        album: String,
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

        let policy = LyricMatch(title: title, artist: artist, duration: duration, album: album)
        let hasSyncedMatch = results.contains(where: policy.verified)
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
        // query by title only and strictly verify duration within +/- 2s
        let stillNoSynced = !results.contains(where: policy.verified)
        if stillNoSynced {
            let titleQuery = title
            if !titleQuery.isEmpty {
                let fallback2 = await queryLRCLIB(
                    queryItems: [URLQueryItem(name: "q", value: titleQuery)],
                    targetDuration: duration,
                    strictDurationTolerance: duration > 0 ? 2 : nil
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
        req.timeoutInterval = 3
        req.setValue("AurisMUSIC/2.0.26 (iOS)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await MetadataDownloads.session.data(for: req)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return [] }
            let rows = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] ?? []
            // A missing field in one result must not discard all other recordings.
            let records = rows.compactMap { row -> LRCLibRecord? in
                guard let bytes = try? JSONSerialization.data(withJSONObject: row) else { return nil }
                return try? JSONDecoder().decode(LRCLibRecord.self, from: bytes)
            }

            return records.compactMap { record in
                guard let recDur = record.duration, recDur > 0 else { return nil }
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
                    id: "verified_lrclib_\(record.id)",
                    trackTitle: record.trackName,
                    artist: record.artistName,
                    duration: recDur,
                    releaseAlbum: record.albumName,
                    sourceName: "LRCLIB (\(Self.formatDuration(recDur)))",
                    lines: lines,
                    isSynced: isSynced
                )
            }
        } catch {
            return []
        }
    }

    // MARK: - Source 3: NetEase Cloud Music (Curated LRC + Bilingual tlyric + Simplified Chinese fallbacks)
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
            let (sData, sResp) = try await MetadataDownloads.session.data(for: searchReq)
            guard (sResp as? HTTPURLResponse)?.statusCode == 200 else { return [] }
            let decoded = try JSONDecoder().decode(NetEaseSearchResponse.self, from: sData)
            guard let songs = decoded.result?.songs, !songs.isEmpty else { return [] }

            let match = LyricMatch(title: fallbackTitle, artist: fallbackArtist, duration: duration)
            let topSongs = songs.filter { song in
                match.accepts(song.name, song.performer, Double(song.duration ?? 0) / 1000)
            }.sorted { a, b in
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
                guard var doc = await fetchNetEaseLyricDoc(
                    songID: song.id,
                    title: song.name ?? "",
                    artist: song.performer,
                    duration: songDur
                ) else {
                    continue
                }
                doc.releaseAlbum = song.album?.name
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
        req.timeoutInterval = 3
        req.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        req.setValue("https://music.163.com/", forHTTPHeaderField: "Referer")

        do {
            let (data, resp) = try await MetadataDownloads.session.data(for: req)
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
                id: "verified_netease_\(songID)",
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

    // Shazam provides a catalog ID but not always a recording duration.
    static func catalogDuration(_ appleID: String?) async -> Double? {
        guard let appleID, let id = Int(appleID), id > 0,
              let url = URL(string: "https://itunes.apple.com/lookup?id=\(id)&country=TW"),
              let (data, response) = try? await MetadataDownloads.session.data(for: URLRequest(url: url, timeoutInterval: 3)),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let record = try? JSONDecoder().decode(ITunesSearchResponse.self, from: data),
              let ms = record.results.first(where: { $0.trackId == id })?.trackTimeMillis, ms > 0 else { return nil }
        return Double(ms) / 1000
    }

    // MARK: - Cross-Locale Metadata Resolver (iTunes TW / US / JP / KR)
    private struct AlternateTrackMeta: Hashable {
        let id: Int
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

        async let twHits = queryITunes(term: term, country: "TW", duration: duration)
        async let usHits = queryITunes(term: term, country: "US", duration: duration)
        async let jpHits = queryITunes(term: term, country: "JP", duration: duration)
        async let krHits = queryITunes(term: term, country: "KR", duration: duration)

        let raw = (await usHits) + (await jpHits) + (await krHits)
        let local = await twHits
        let original = LyricMatch(title: title, artist: artist, duration: duration)
        let ids = Set((local + raw).filter { original.accepts($0.title, $0.artist, duration) }.map(\.id))
        var catalog = raw
        if let id = ids.sorted().first, !raw.contains(where: { ids.contains($0.id) && !original.accepts($0.title, $0.artist, duration) }) {
            async let us = queryITunes(term: String(id), country: "US", duration: duration, lookup: true)
            async let jp = queryITunes(term: String(id), country: "JP", duration: duration, lookup: true)
            async let kr = queryITunes(term: String(id), country: "KR", duration: duration, lookup: true)
            catalog += (await us) + (await jp) + (await kr)
        }
        var seen = Set<String>()
        return catalog.filter {
            ids.contains($0.id) && !original.accepts($0.title, $0.artist, duration)
                && seen.insert($0.title + "|" + $0.artist).inserted
        }
    }

    private func queryITunes(term: String, country: String, duration: TimeInterval, lookup: Bool = false) async -> [AlternateTrackMeta] {
        var comp = URLComponents(string: lookup ? "https://itunes.apple.com/lookup" : "https://itunes.apple.com/search")!
        comp.queryItems = [
            URLQueryItem(name: lookup ? "id" : "term", value: term),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "country", value: country),
            URLQueryItem(name: "limit", value: "5")
        ]
        guard let url = comp.url else { return [] }
        var req = URLRequest(url: url)
        req.timeoutInterval = 3

        do {
            let (data, resp) = try await MetadataDownloads.session.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else { return [] }
            let decoded = try JSONDecoder().decode(ITunesSearchResponse.self, from: data)
            return decoded.results.compactMap { item in
                guard let name = item.trackName, !name.isEmpty,
                      let art = item.artistName, !art.isEmpty
                else { return nil }
                guard let id = item.trackId, let ms = item.trackTimeMillis, abs(Double(ms)/1000 - duration) <= 3 else { return nil }
                return AlternateTrackMeta(id: id, title: name, artist: art)
            }
        } catch {
            return []
        }
    }

    // MARK: - Normalization Helpers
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
        let trackId: Int?
        let trackName: String?
        let artistName: String?
        let trackTimeMillis: Int?
    }
    let results: [Item]
}

private struct BetterLyricsResponse: Decodable {
    let ttml: String?
}

private struct LRCLibRecord: Decodable {
    let id: Int
    let trackName: String
    let artistName: String
    let albumName: String?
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
            let artists: [LyricMatch.Artist]?
            let album: LyricMatch.Artist?
            var performer: String { artists?.compactMap { $0.name }.joined(separator: ", ") ?? "" }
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

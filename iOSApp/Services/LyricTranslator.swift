import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Dynamic-Lyrics-app style 2-tier lyric translator:
/// - Tier 1: Fetches human-proofread bilingual translations (tlyric) matched by title/artist/duration
///           and converts Simplified Chinese to Taiwan Traditional Chinese (Hans -> Hant).
/// - Tier 2: Falls back to line-aligned Traditional Chinese (zh-TW) translation for any remaining foreign lines.
public final class LyricTranslator: Sendable {
    public init() {}

    public func needsTranslation(_ document: LyricsDocument) -> Bool {
        guard !document.isChineseSong, !document.lines.isEmpty, !document.isInstrumental else { return false }
        let nonEmptyLines = document.vocalLines.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !nonEmptyLines.isEmpty else { return false }
        return nonEmptyLines.contains { $0.translatedText?.isEmpty != false }
    }

    public func translateToTraditionalChinese(_ document: LyricsDocument) async -> LyricsDocument {
        guard needsTranslation(document) else { return document.originalIfChinese }
        var rows = document.vocalLines

        // Tier 1: Try human-proofread bilingual lyrics (NetEase tlyric) — natural phrasing like 靈動歌詞
        if let humanTranslated = await fetchHumanTranslatedLines(
            title: document.trackTitle,
            artist: document.artist,
            duration: document.duration
        ), !humanTranslated.isEmpty {
            var usedHumanIndices = Set<Int>()
            let counts = Dictionary(grouping: rows, by: { $0.startTime }).mapValues { $0.count }
            for idx in rows.indices {
                // A time-only translation cannot identify a simultaneous singer.
                guard counts[rows[idx].startTime] == 1, rows[idx].voice?.background != true,
                      rows[idx].companions == nil, !rows[idx].text.contains("\n") else { continue }
                if let existing = rows[idx].translatedText, !existing.isEmpty {
                    continue
                }
                let targetTime = rows[idx].startTime
                if let best = humanTranslated.enumerated()
                    .filter({ !usedHumanIndices.contains($0.offset) })
                    .min(by: { abs($0.element.startTime - targetTime) < abs($1.element.startTime - targetTime) }),
                   abs(best.element.startTime - targetTime) <= 1.4 {
                    let trad = Self.toTraditionalChinese(best.element.text)
                    if !trad.isEmpty && trad != rows[idx].text {
                        rows[idx].translatedText = trad
                        usedHumanIndices.insert(best.offset)
                    }
                }
            }
            // Do NOT return early: let Tier 2 seamlessly backfill any remaining unmatched lines!
        }

        // Tier 2: Line-aligned zh-TW batch translation fallback
        let chunkSize = 16
        var start = 0
        while start < rows.count {
            let end = min(start + chunkSize, rows.count)
            let batchIndices = Array(start..<end).filter {
                rows[$0].translatedText == nil || rows[$0].translatedText?.isEmpty == true
            }
            if !batchIndices.isEmpty {
                guard !Task.isCancelled else { return document }
                let batch = TranslationBatch(indices: batchIndices, rows: rows)
                if let block = await translateTextBlock(batch.payload, targetLang: "zh-TW") {
                    batch.apply(parseMarkedLines(block), to: &rows)
                }
            }
            start = end
        }
        var values: [UUID: String] = [:]
        for row in rows { values[row.id] = row.translatedText }
        return document.updatingTranslations(values)
    }

    // Give every physical line its own marker, then reassemble each voice by
    // position. A missing response must not move text into the next voice.
    struct TranslationBatch {
        let payload: String
        let ranges: [Int: Range<Int>]
        init(indices: [Int], rows: [LyricLine]) {
            var parts: [String] = []
            var mapping: [Int: Range<Int>] = [:]
            for i in indices {
                let first = parts.count
                parts += rows[i].text.components(separatedBy: "\n")
                mapping[i] = first..<parts.count
            }
            ranges = mapping
            payload = parts.enumerated().map { "[\($0.offset)] \($0.element)" }.joined(separator: "\n")
        }

        func apply(_ mapped: [Int: String], to rows: inout [LyricLine]) {
            for (i, range) in ranges {
                let original = rows[i].text.components(separatedBy: "\n")
                let parts = range.compactMap { marker -> String? in
                    let input = original[marker - range.lowerBound]
                    return input.trimmingCharacters(in: .whitespaces).isEmpty ? input : mapped[marker]
                }
                guard parts.count == range.count else { continue }
                let trad = LyricTranslator.toTraditionalChinese(parts.joined(separator: "\n"))
                if !trad.isEmpty && trad != rows[i].text { rows[i].translatedText = trad }
            }
        }
    }

    // MARK: - Tier 1: Human Bilingual Lyric Lookup (tlyric)
    private func fetchHumanTranslatedLines(title: String, artist: String, duration: TimeInterval) async -> [LyricLine]? {
        let query = "\(TitleNormalizer.clean(title)) \(TitleNormalizer.clean(artist))".trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return nil }

        var searchComp = URLComponents(string: "https://music.163.com/api/search/get/web")!
        searchComp.queryItems = [
            URLQueryItem(name: "s", value: query),
            URLQueryItem(name: "type", value: "1"),
            URLQueryItem(name: "limit", value: "6")
        ]
        guard let searchURL = searchComp.url else { return nil }

        var searchReq = URLRequest(url: searchURL)
        searchReq.timeoutInterval = 8
        searchReq.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        searchReq.setValue("https://music.163.com/", forHTTPHeaderField: "Referer")

        do {
            let (sData, sResp) = try await MetadataDownloads.session.data(for: searchReq)
            guard (sResp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            let decoded = try JSONDecoder().decode(NetEaseSearchResp.self, from: sData)
            guard let songs = decoded.result?.songs, !songs.isEmpty else { return nil }

            let match = LyricMatch(title: title, artist: artist, duration: duration)
            let matches = songs.filter { song in
                let performer = song.artists?.compactMap { $0.name }.joined(separator: ", ")
                return match.accepts(song.name, performer, Double(song.duration ?? 0) / 1000)
            }
            guard let bestSong = matches.min(by: { a, b in
                abs(Double(a.duration ?? 0) / 1000 - duration) < abs(Double(b.duration ?? 0) / 1000 - duration)
            }) else { return nil }

            var lyricComp = URLComponents(string: "https://music.163.com/api/song/lyric")!
            lyricComp.queryItems = [
                URLQueryItem(name: "id", value: String(bestSong.id)),
                URLQueryItem(name: "lv", value: "1"),
                URLQueryItem(name: "tv", value: "1")
            ]
            guard let lyricURL = lyricComp.url else { return nil }
            var lyricReq = URLRequest(url: lyricURL)
            lyricReq.timeoutInterval = 8
            lyricReq.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
            lyricReq.setValue("https://music.163.com/", forHTTPHeaderField: "Referer")

            let (lData, lResp) = try await MetadataDownloads.session.data(for: lyricReq)
            guard (lResp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            let lyricDecoded = try JSONDecoder().decode(NetEaseLyricResp.self, from: lData)
            guard let tlyric = lyricDecoded.tlyric?.lyric, !tlyric.isEmpty else { return nil }

            return LyricsParser.parseLRC(tlyric, defaultDuration: duration)
        } catch {
            return nil
        }
    }

    // MARK: - Tier 2: Line-Aligned Translation Fallback
    private func translateTextBlock(_ text: String, targetLang: String) async -> String? {
        var components = URLComponents(string: "https://translate.googleapis.com/translate_a/single")!
        components.queryItems = [
            URLQueryItem(name: "client", value: "gtx"),
            URLQueryItem(name: "sl", value: "auto"),
            URLQueryItem(name: "tl", value: targetLang),
            URLQueryItem(name: "dt", value: "t"),
            URLQueryItem(name: "q", value: text)
        ]

        guard let url = components.url else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 12
        req.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await MetadataDownloads.session.data(for: req)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            guard let json = try JSONSerialization.jsonObject(with: data) as? [Any],
                  let segments = json.first as? [Any] else { return nil }

            var output = ""
            for seg in segments {
                if let pair = seg as? [Any], let translatedPart = pair.first as? String {
                    output += translatedPart
                }
            }
            return output.isEmpty ? nil : output
        } catch {
            return nil
        }
    }

    private func parseMarkedLines(_ block: String) -> [Int: String] {
        var result: [Int: String] = [:]
        let regex = try? NSRegularExpression(pattern: #"^\s*[\[\【](\d+)[\]\】]\s*(.+)$"#)
        for line in block.components(separatedBy: .newlines) {
            let ns = line as NSString
            if let match = regex?.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)),
               let idx = Int(ns.substring(with: match.range(at: 1))) {
                result[idx] = ns.substring(with: match.range(at: 2)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return result
    }

    /// Native offline Simplified -> Traditional Chinese conversion via Apple StringTransform.
    public static func toTraditionalChinese(_ text: String) -> String {
        return text.applyingTransform(StringTransform("Hans-Hant"), reverse: false) ?? text
    }
}

private struct NetEaseSearchResp: Decodable {
    struct ResultBody: Decodable {
        struct Song: Decodable {
            let id: Int
            let name: String?
            let artists: [LyricMatch.Artist]?
            let duration: Int?
        }
        let songs: [Song]?
    }
    let result: ResultBody?
}

private struct NetEaseLyricResp: Decodable {
    struct LyricBody: Decodable {
        let lyric: String?
    }
    let tlyric: LyricBody?
}

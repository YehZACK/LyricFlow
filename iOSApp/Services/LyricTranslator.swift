import Foundation

/// Dynamic-Lyrics-app style 2-tier lyric translator:
/// - Tier 1: Fetches human-proofread bilingual translations (tlyric) matched by title/artist/duration
///           and converts Simplified Chinese to Taiwan Traditional Chinese (Hans -> Hant).
/// - Tier 2: Falls back to line-aligned Traditional Chinese (zh-TW) translation for any remaining foreign lines.
public final class LyricTranslator: Sendable {
    public init() {}

    public func needsTranslation(_ document: LyricsDocument) -> Bool {
        guard !document.lines.isEmpty, !document.isInstrumental else { return false }
        let existingTranslations = document.lines.filter {
            if let t = $0.translatedText, !t.isEmpty { return true }
            return false
        }.count
        if existingTranslations > max(1, document.lines.count / 3) {
            return false
        }

        let sample = document.lines.prefix(12).map(\.text).joined()
        guard !sample.isEmpty else { return false }
        let cjkCount = sample.unicodeScalars.filter { scalar in
            (0x4E00...0x9FFF).contains(scalar.value) || (0x3400...0x4DBF).contains(scalar.value)
        }.count
        let ratio = Double(cjkCount) / Double(sample.unicodeScalars.count)
        return ratio < 0.35
    }

    public func translateToTraditionalChinese(_ document: LyricsDocument) async -> LyricsDocument {
        guard needsTranslation(document) else { return document }
        var updated = document

        // Tier 1: Try human-proofread bilingual lyrics (NetEase tlyric) — natural phrasing like 靈動歌詞
        if let humanTranslated = await fetchHumanTranslatedLines(
            title: document.trackTitle,
            artist: document.artist,
            duration: document.duration
        ), !humanTranslated.isEmpty {
            var matchedCount = 0
            for idx in updated.lines.indices {
                let targetTime = updated.lines[idx].startTime
                if let match = humanTranslated.min(by: { abs($0.startTime - targetTime) < abs($1.startTime - targetTime) }),
                   abs(match.startTime - targetTime) <= 0.85 {
                    let trad = Self.toTraditionalChinese(match.text)
                    if !trad.isEmpty && trad != updated.lines[idx].text {
                        updated.lines[idx].translatedText = trad
                        matchedCount += 1
                    }
                }
            }
            if matchedCount >= max(2, updated.lines.count / 3) {
                return updated
            }
        }

        // Tier 2: Line-aligned zh-TW batch translation fallback
        let chunkSize = 16
        var start = 0
        while start < updated.lines.count {
            let end = min(start + chunkSize, updated.lines.count)
            let batchIndices = Array(start..<end).filter {
                updated.lines[$0].translatedText == nil || updated.lines[$0].translatedText?.isEmpty == true
            }
            if !batchIndices.isEmpty {
                // Use unique line markers so Google Translate never merges/drops lines
                let payload = batchIndices.enumerated().map { pos, idx in
                    "[\(pos)] \(updated.lines[idx].text)"
                }.joined(separator: "\n")

                if let translatedBlock = await translateTextBlock(payload, targetLang: "zh-TW") {
                    let mapped = parseMarkedLines(translatedBlock)
                    for (pos, idx) in batchIndices.enumerated() {
                        if let raw = mapped[pos] {
                            let trad = Self.toTraditionalChinese(raw)
                            if !trad.isEmpty && trad != updated.lines[idx].text {
                                updated.lines[idx].translatedText = trad
                            }
                        }
                    }
                }
            }
            start = end
        }
        return updated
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
            let (sData, sResp) = try await URLSession.shared.data(for: searchReq)
            guard (sResp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            let decoded = try JSONDecoder().decode(NetEaseSearchResp.self, from: sData)
            guard let songs = decoded.result?.songs, !songs.isEmpty else { return nil }

            // Pick closest duration match (within +/- 5s preferred)
            let bestSong = songs.min { a, b in
                let aDur = Double(a.duration ?? 0) / 1000.0
                let bDur = Double(b.duration ?? 0) / 1000.0
                return abs(aDur - duration) < abs(bDur - duration)
            } ?? songs[0]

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

            let (lData, lResp) = try await URLSession.shared.data(for: lyricReq)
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
            let (data, response) = try await URLSession.shared.data(for: req)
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
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        return trimmed.applyingTransform(StringTransform("Hans-Hant"), reverse: false) ?? trimmed
    }
}

private struct NetEaseSearchResp: Decodable {
    struct ResultBody: Decodable {
        struct Song: Decodable {
            let id: Int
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

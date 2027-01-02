import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Read-only text lookups. Never forward player credentials or request audio.
struct RegionalLyrics: Sendable {
    let title: String
    let artist: String
    let duration: Double
    var album = ""
    private typealias Row = [String: Any]
    private var keyword: String {
        let text = title + " " + artist
        return text.applyingTransform(StringTransform("Hant-Hans"), reverse: false) ?? text
    }

    private func request(_ base: String, _ params: [String:String]) async -> Data? {
        guard !Task.isCancelled, var url = URLComponents(string: base) else { return nil }
        if !params.isEmpty { url.queryItems = params.map { URLQueryItem(name: $0.key, value: $0.value) } }
        guard let endpoint = url.url else { return nil }
        var req = URLRequest(url: endpoint, timeoutInterval: 4)
        req.httpShouldHandleCookies = false
        req.setValue("AurisMUSIC/2.0.26", forHTTPHeaderField: "User-Agent")
        guard let (data, res) = try? await MetadataDownloads.session.data(for: req),
              (res as? HTTPURLResponse)?.statusCode == 200, data.count <= 2_000_000,
              !Task.isCancelled else { return nil }
        return data
    }

    private func json(_ base: String, _ params: [String:String]) async -> Row {
        guard let data = await request(base, params) else { return [:] }
        return (try? JSONSerialization.jsonObject(with: data) as? Row) ?? [:]
    }

    private struct Hit {
        let key, name, singer: String
        let seconds: Double
        var release: String? = nil
    }
    private func best(_ rows: [Row]?, _ decode: (Row) -> Hit?) -> Hit? {
        let match = LyricMatch(title: title, artist: artist, duration: duration, album: album)
        return rows?.compactMap(decode).filter { !$0.key.isEmpty && match.acceptsRelease($0.release) && match.accepts($0.name, $0.singer, $0.seconds) }
            .min { abs($0.seconds - duration) < abs($1.seconds - duration) }
    }
    private func value(_ x: Any?) -> String {
        (x as? String) ?? (x as? NSNumber)?.stringValue ?? ""
    }
    private func text(_ x: Any?) -> String {
        let raw = value(x)
        if raw.contains("[") { return raw }
        guard let data = Data(base64Encoded: raw, options: .ignoreUnknownCharacters) else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }
    private func document(_ provider: String, _ label: String, _ hit: Hit,
                          _ lines: [LyricLine]) -> [LyricsDocument] {
        guard !lines.isEmpty else { return [] }
        return [LyricsDocument(id: "verified_\(provider)_\(hit.key)", trackTitle: hit.name, artist: hit.singer,
            duration: hit.seconds, releaseAlbum: hit.release, sourceName: label, lines: lines, isSynced: true)]
    }

    func qq() async -> [LyricsDocument] {
        let search = await json("https://c.y.qq.com/soso/fcgi-bin/client_search_cp",
            ["w":keyword, "p":"1", "n":"12", "format":"json", "t":"0"])
        let song = (search["data"] as? Row)?["song"] as? Row
        guard let hit = best(song?["list"] as? [Row], { row in
            let names = (row["singer"] as? [Row])?.compactMap { $0["name"] as? String }
            return Hit(key: value(row["songmid"]), name: value(row["songname"]),
                       singer: names?.joined(separator: ", ") ?? "", seconds: Double(value(row["interval"])) ?? 0, release: row["albumname"] as? String)
        }) else { return [] }
        let response = await json("https://c.y.qq.com/lyric/fcgi-bin/fcg_query_lyric_new.fcg",
            ["songmid":hit.key, "format":"json", "nobase64":"1", "g_tk":"5381"])
        var lines = LyricsParser.parseLRC(text(response["lyric"]), defaultDuration: hit.seconds)
        let trans = LyricsParser.parseLRC(text(response["trans"]), defaultDuration: hit.seconds)
        for i in lines.indices {
            let time = lines[i].startTime
            if let other = trans.min(by: { abs($0.startTime-time) < abs($1.startTime-time) }),
               abs(other.startTime-time) <= 0.45, other.text != lines[i].text,
               other.text.range(of: #"\p{Han}"#, options: .regularExpression) != nil {
                lines[i].translatedText = LyricTranslator.toTraditionalChinese(other.text)
            }
        }
        return document("qq", "QQ 音樂", hit, lines)
    }

    func kugou() async -> [LyricsDocument] {
        let search = await json("https://lyrics.kugou.com/search",
            ["ver":"1", "man":"yes", "client":"pc", "keyword":keyword,
             "duration":String(Int(duration * 1000))])
        let rows = search["candidates"] as? [Row]
        guard let hit = best(rows, { row in
            let seconds = (Double(value(row["duration"])) ?? 0) / 1000
            return Hit(key: value(row["id"]), name: value(row["song"]),
                       singer: value(row["singer"]).replacingOccurrences(of: "、", with: ", "), seconds: seconds, release: row["album_name"] as? String)
        }), let token = rows?.first(where: { value($0["id"]) == hit.key })?["accesskey"] as? String else { return [] }
        let result = await json("https://lyrics.kugou.com/download",
            ["ver":"1", "client":"pc", "id":hit.key, "accesskey":token, "fmt":"lrc", "charset":"utf8"])
        return document("kugou", "酷狗音樂", hit, LyricsParser.parseLRC(text(result["content"]), defaultDuration: hit.seconds))
    }

    func kuwo() async -> [LyricsDocument] {
        let search = await json("https://search.kuwo.cn/r.s",
            ["all":keyword, "ft":"music", "pn":"0", "rn":"12", "rformat":"json", "encoding":"utf8", "mobi":"1"])
        guard let hit = best(search["abslist"] as? [Row], { row in
            Hit(key: value(row["MUSICRID"]).replacingOccurrences(of: "MUSIC_", with: ""),
                name: value(row["SONGNAME"]), singer: value(row["ARTIST"]), seconds: Double(value(row["DURATION"])) ?? 0, release: row["ALBUM"] as? String)
        }) else { return [] }
        let result = await json("https://m.kuwo.cn/newh5/singles/songinfoandlrc", ["musicId":hit.key])
        guard let rows = (result["data"] as? Row)?["lrclist"] as? [Row] else { return [] }
        let stamps = rows.compactMap { row -> (Double,String)? in
            guard let start = Double(value(row["time"])), start.isFinite, start >= 0,
                  let line = row["lineLyric"] as? String, !line.isEmpty else { return nil }
            return (start, line)
        }.sorted { $0.0 < $1.0 }
        let lines = stamps.indices.map { i in
            LyricLine(startTime: stamps[i].0, endTime: i+1 < stamps.count ? stamps[i+1].0 : hit.seconds,
                      text: stamps[i].1)
        }
        return document("kuwo", "酷我音樂", hit, lines)
    }

    func beautiful(_ id: String) async -> [LyricsDocument] {
        guard id.range(of: "^[A-Za-z0-9]{22}$", options: .regularExpression) != nil,
              let data = await request("https://beautiful-lyrics.socalifornian.live/lyrics/" + id, [:]),
              let body = try? JSONDecoder().decode(BeautifulLyricsResponse.self, from: data) else { return [] }
        let lines = Self.convertBeautifulLyrics(body, fallbackDuration: duration)
        return document("spotify", "Beautiful Lyrics", Hit(key: id, name: title, singer: artist, seconds: duration), lines)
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

        default: return []
        }
    }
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

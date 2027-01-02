import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

/// Cleans noisy suffixes like "(feat. ...)", "- Remastered", "(Live)" to maximize lyric search hit rate.
public enum TitleNormalizer {
    private static let patterns: [String] = [
        #"\s*[\(\[\{].*?(feat\.?|ft\.?|remaster|live|ver\.?|version|deluxe|radio edit|official).*?[\)\]\}]"#,
        #"\s*-\s*(remaster(ed)?|live|single|mono|stereo|radio edit).*$"#,
        #"\s+feat\..*$"#,
        #"\s+ft\..*$"#
    ]

    public static func clean(_ input: String) -> String {
        var result = input.trimmingCharacters(in: .whitespacesAndNewlines)
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                let range = NSRange(result.startIndex..<result.endIndex, in: result)
                result = regex.stringByReplacingMatches(in: result, options: [], range: range, withTemplate: "")
            }
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func canonicalTrackKey(title: String, artist: String) -> String {
        let t = clean(title).lowercased()
        let a = clean(artist).lowercased()
        return "\(a)::\(t)"
    }
}

/// Parses standard LRC, word-by-word Enhanced LRC (<mm:ss.xx>), and Apple/W3C TTML files.
public enum LyricsParser {
    // MARK: - LRC & Enhanced LRC
    public static func parseLRC(_ raw: String, defaultDuration: TimeInterval = 240) -> [LyricLine] {
        let lineTagRegex = try? NSRegularExpression(pattern: #"\[(\d{1,2}):(\d{2})(?:[\.:](\d{1,3}))?\]"#)
        let wordTagRegex = try? NSRegularExpression(pattern: #"<(\d{1,2}):(\d{2})(?:[\.:](\d{1,3}))?>([^<]*)"#)

        // LRC positive offsets advance the lyrics relative to the media clock.
        // Scan once: a producer may write the global tag after the last cue.
        let offset = raw.range(of: #"(?i)\[offset\s*:\s*[+-]?[0-9]+\s*\]"#, options: [.regularExpression, .backwards])
            .flatMap { Int(raw[$0].filter { $0.isNumber || $0 == "-" || $0 == "+" }) } ?? 0
        let advance = Double(offset) / 1000
        var rawEntries: [(time: TimeInterval, text: String, words: [LyricWord])] = []

        for line in raw.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, let regex = lineTagRegex else { continue }

            let nsLine = trimmed as NSString
            let matches = regex.matches(in: trimmed, range: NSRange(location: 0, length: nsLine.length))
            guard !matches.isEmpty else { continue }

            let lastMatchEnd = matches.last!.range.location + matches.last!.range.length
            let content = nsLine.substring(from: lastMatchEnd).trimmingCharacters(in: .whitespaces)
            guard !content.isEmpty else { continue }

            // Parse optional Enhanced LRC word tags
            var parsedWords: [LyricWord] = []
            var plainText = content
            if let wRegex = wordTagRegex {
                let nsContent = content as NSString
                let wMatches = wRegex.matches(in: content, range: NSRange(location: 0, length: nsContent.length))
                if !wMatches.isEmpty {
                    var combined = nsContent.substring(to: wMatches[0].range.location)
                    var tempWords: [(TimeInterval, String)] = []
                    for m in wMatches {
                        let t = extractTime(from: nsContent, match: m)
                        let wordStr = nsContent.substring(with: m.range(at: 4))
                        tempWords.append((t, wordStr))
                        combined += wordStr
                    }
                    plainText = combined.trimmingCharacters(in: .whitespaces)
                    for i in tempWords.indices {
                        let start = tempWords[i].0
                        let end = (i + 1 < tempWords.count) ? tempWords[i + 1].0 : start + 0.5
                        parsedWords.append(LyricWord(startTime: start, endTime: end, text: tempWords[i].1))
                    }
                }
            }

            let firstStamp = extractTime(from: nsLine, match: matches[0])
            for m in matches {
                let timestamp = extractTime(from: nsLine, match: m)
                let shift = timestamp - firstStamp - advance
                let words = parsedWords.compactMap { word -> LyricWord? in
                    let start = max(0, word.startTime + shift)
                    let end = word.endTime + shift
                    guard end > start, !word.text.isEmpty else { return nil }
                    return LyricWord(startTime: start, endTime: end, text: word.text)
                }
                rawEntries.append((timestamp - advance, plainText, words))
            }
        }

        rawEntries.sort { $0.time < $1.time }

        // Merge duplicate timestamps (commonly used for bilingual LRC: line 1 original, line 2 translation)
        var merged: [(time: TimeInterval, text: String, translation: String?, words: [LyricWord])] = []
        for entry in rawEntries {
            if let last = merged.last, abs(last.time - entry.time) < 0.0005 {
                let idx = merged.count - 1
                merged[idx].translation = entry.text
            } else {
                merged.append((entry.time, entry.text, nil, entry.words))
            }
        }

        // Filter out leading/embedded credit metadata lines ("作词 :", "作曲 :", "編曲 :", etc.)
        let filtered = merged.enumerated().filter { idx, item in
            !(idx < 14 && isCreditMetadataLine(item.text))
        }.map(\.element)

        return filtered.enumerated().map { idx, item in
            let nextStart = (idx + 1 < filtered.count) ? filtered[idx + 1].time : max(item.time + 5.0, defaultDuration)
            return LyricLine(
                startTime: max(0, item.time),
                endTime: max(0.001, nextStart),
                text: item.text,
                translatedText: item.translation,
                words: item.words
            )
        }
    }

    private static func isCreditMetadataLine(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        let pattern = #"^(作[词詞]|作曲|编曲|編曲|制作人?|製作人?|混音|母[带帶]|录[音製]|錄[音製]|和[声聲]|监制|監製|统[筹籌]|統[籌]|出品|发行|發行|鸣谢|鳴謝|吉他|贝斯|貝斯|鼓|键盘|鍵盤|弦[乐樂]|合音|配唱|词|曲|OP|SP|Lyrics by|Written by|Composed by|Produced by|Arranged by|Mixed by|Mastered by)\s*[:：\-]"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return false
        }
        let range = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
        return regex.firstMatch(in: trimmed, range: range) != nil
    }

    // MARK: - TTML (W3C / Apple Music Timed Text)
    public static func parseTTML(_ data: Data) -> [LyricLine] {
        let delegate = TTMLParserDelegate()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.shouldProcessNamespaces = true
        parser.shouldResolveExternalEntities = false
        guard parser.parse(), parser.parserError == nil else { return [] }
        return delegate.lines.sorted { $0.startTime < $1.startTime }
    }

    private static func extractTime(from nsString: NSString, match: NSTextCheckingResult) -> TimeInterval {
        let min = Double(nsString.substring(with: match.range(at: 1))) ?? 0
        let sec = Double(nsString.substring(with: match.range(at: 2))) ?? 0
        var frac: Double = 0
        if match.range(at: 3).location != NSNotFound {
            let fracStr = nsString.substring(with: match.range(at: 3))
            if fracStr.count == 2 {
                frac = (Double(fracStr) ?? 0) / 100.0
            } else if fracStr.count == 3 {
                frac = (Double(fracStr) ?? 0) / 1000.0
            } else {
                frac = (Double(fracStr) ?? 0) / 10.0
            }
        }
        return min * 60.0 + sec + frac
    }
}

private final class TTMLParserDelegate: NSObject, XMLParserDelegate {
    private(set) var lines: [LyricLine] = []
    private var fps = 30.0
    private var ticks = 1.0
    private var subframes = 1.0
    private var firstSinger: String?

    private struct Scope {
        var begin: Double?
        var end: Double?
        var agent: String?
        var background = false
        var preserve = false
        var lane = 0
        var timing = 0
    }
    private struct Run {
        var text: String
        let scope: Scope
    }
    private var stack = [Scope()]
    private var paragraph: Scope?
    private var runs: [Run] = []
    private var singerLanes: [String: Int] = [:]
    private var serial = 0
    private var metadataDepth = 0

    func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?, attributes attrs: [String: String] = [:]) {
        if metadataDepth > 0 || elementName == "metadata" {
            metadataDepth += 1
            return
        }
        if elementName == "tt" {
            func rate(_ key: String) -> Double? {
                guard let v = Double(attrs["ttp:" + key] ?? attrs[key] ?? ""), v.isFinite, v > 0 else { return nil }
                return v
            }
            let frameRate = rate("frameRate")
            fps = frameRate ?? 30
            let ratio = (attrs["ttp:frameRateMultiplier"] ?? "").split(separator: " ").compactMap { Double($0) }
            if ratio.count == 2, ratio.allSatisfy({ $0.isFinite && $0 > 0 }) { fps *= ratio[0] / ratio[1] }
            subframes = rate("subFrameRate") ?? 1
            ticks = rate("tickRate") ?? (frameRate == nil ? 1 : fps * subframes)
        }
        serial += 1
        var scope = stack.last ?? Scope()
        if let space = attrs["xml:space"] { scope.preserve = space == "preserve" }
        let agent = attrs["ttm:agent"] ?? attrs["agent"]
        let role = attrs["ttm:role"] ?? attrs["role"]
        let background = role?.split(whereSeparator: { $0.isWhitespace }).contains("x-bg") == true
        if elementName == "span" {
            if background && !scope.background {
                scope.lane = serial
            } else if let agent, !agent.isEmpty, agent != scope.agent {
                // Some producers tag each word with the same singer.
                let key = "\(scope.lane)/\(agent)"
                scope.lane = singerLanes[key] ?? serial
                singerLanes[key] = scope.lane
            }
        }
        if let agent, !agent.isEmpty { scope.agent = agent }
        scope.background = scope.background || background
        if elementName == "p" || elementName == "span" || elementName == "div" || elementName == "body" {
            let start = parseTTMLTime(attrs["begin"])
            // Apple-style syllables often contain document clocks, including
            // seconds with an s suffix. A child starting before its container
            // instead uses offsets local to that container. Shift both ends.
            let parent = scope.begin ?? 0
            let origin = (start ?? parent) < parent ? parent : 0
            if let start { scope.begin = start + origin }
            if let end = parseTTMLTime(attrs["end"]) { scope.end = end + origin }
            else if let duration = parseTTMLTime(attrs["dur"]), let begin = scope.begin,
                    (begin + duration).isFinite { scope.end = begin + duration }
            if elementName == "p" {
                // A missing paragraph begin still takes its first sung word.
                if start == nil { scope.begin = nil }
                scope.lane = 0
                scope.timing = 0
                paragraph = scope
                runs.removeAll(keepingCapacity: true)
                singerLanes.removeAll(keepingCapacity: true)
            } else if start != nil || attrs["end"] != nil || attrs["dur"] != nil {
                scope.timing = serial
            }
        }
        stack.append(scope)
        if elementName == "br", paragraph != nil {
            if scope.timing != 0 {
                append("\n")
            } else {
                var br = scope
                br.preserve = true
                runs.append(Run(text: "\n", scope: br))
            }
        }
    }

    private func append(_ text: String) {
        guard paragraph != nil, let scope = stack.last, !text.isEmpty else { return }
        if let last = runs.last, last.scope.timing == scope.timing, last.scope.lane == scope.lane,
           last.scope.preserve == scope.preserve {
            runs[runs.count - 1].text += text
        } else {
            runs.append(Run(text: text, scope: scope))
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { append(string) }
    func parser(_ parser: XMLParser, foundCDATA data: Data) { append(String(decoding: data, as: UTF8.self)) }

    func parser(_ parser: XMLParser, didEndElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?) {
        if metadataDepth > 0 { metadataDepth -= 1; return }
        if elementName == "p", let paragraph {
            finish(paragraph)
            self.paragraph = nil
        }
        if stack.count > 1 { stack.removeLast() }
    }

    private func finish(_ p: Scope) {
        // Layout-only indentation between tags is not a sung line break. An
        // explicit br is recorded separately from XML formatting whitespace.
        let content = runs.filter { run in
            run.scope.preserve || !run.text.contains("\n") ||
                !run.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        guard let first = p.begin ?? content.compactMap({ $0.scope.begin }).min() else { return }
        let last = p.end ?? content.compactMap({ $0.scope.end }).max()
        var groups: [Int: [Run]] = [:]
        for (i, run) in content.enumerated() {
            var lane = run.scope.lane
            if lane == 0, i > 0, i + 1 < content.count,
               run.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               content[i - 1].scope.lane == content[i + 1].scope.lane {
                lane = content[i - 1].scope.lane
            }
            groups[lane, default: []].append(run)
        }
        let lanes = groups.keys.sorted()
        var parts: [LyricLine] = []
        for key in lanes {
            guard let chunks = groups[key], let scope = chunks.first?.scope else { continue }
            let text = chunks.map(\.text).joined()
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            // Untimed spaces and punctuation surrounding a harmony must not
            // extend its highlights to the full paragraph.
            let timed = chunks.filter {
                $0.scope.timing != 0 && $0.scope.begin != nil &&
                    !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            let anchors = timed.isEmpty ? chunks : timed
            let ownStart = anchors.compactMap { $0.scope.begin }.min()
            let ownEnd = anchors.compactMap { $0.scope.end }.max()
            let start = (key == 0 ? p.begin : nil) ?? ownStart ?? first
            let limit = (key == 0 ? p.end : nil) ?? ownEnd ?? last
            let latest = anchors.compactMap { $0.scope.begin }.max() ?? start
            let end = limit.flatMap { $0 > latest ? $0 : nil } ?? latest + 4
            // A timed wrapper can have text before and after a timed child.
            // Split its interval at child boundaries without duplicating the child.
            var words: [LyricWord] = []
            for (index, run) in timed.enumerated() {
                guard let raw = run.scope.begin else { continue }
                let begin = max(raw, words.last?.endTime ?? start)
                var stop = run.scope.end ?? end
                if index + 1 < timed.count, let next = timed[index + 1].scope.begin, next > begin {
                    stop = min(stop, next)
                }
                guard stop > begin else { continue }
                words.append(LyricWord(startTime: begin, endTime: stop, text: run.text))
            }
            let agent = scope.agent
            if !scope.background, firstSinger == nil, let agent, agent != "v1000" {
                firstSinger = agent == "v2" ? "v1" : agent
            }
            let secondary = agent != nil && agent != "v1000" && agent != (firstSinger ?? "v1")
            let voice = LyricVoice(agent: agent, secondary: secondary, background: scope.background)
            parts.append(LyricLine(startTime: start, endTime: end, text: text, words: words, voice: voice))
        }
        guard !parts.isEmpty else { return }
        let primary = parts.remove(at: parts.firstIndex { $0.voice?.background == false } ?? 0)
        lines.append(LyricLine(startTime: primary.startTime, endTime: primary.endTime,
                               text: primary.text, words: primary.words, voice: primary.voice,
                               companions: parts.isEmpty ? nil : parts,
                               sourceText: parts.isEmpty ? nil : content.map(\.text).joined()))
    }

    private func parseTTMLTime(_ value: String?) -> TimeInterval? {
        guard var value = value?.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
        let units: [(String, Double)] = [("ms",0.001), ("s",1), ("m",60), ("h",3600), ("f",1/fps), ("t",1/ticks)]
        let unit = units.first { value.hasSuffix($0.0) }
        if let unit { value.removeLast(unit.0.count) }
        var components = value.split(separator: ":", omittingEmptySubsequences: false)
        guard (1...4).contains(components.count) else { return nil }
        var fraction = 0.0
        if components.count == 4 {
            let frames = components.removeLast().split(separator: ".", omittingEmptySubsequences: false)
            guard (1...2).contains(frames.count), let f = Int(frames[0]), f >= 0, Double(f) < ceil(fps),
                  let sub = Int(frames.count == 2 ? String(frames[1]) : "0"), sub >= 0, Double(sub) < subframes else { return nil }
            fraction = (Double(f) + Double(sub) / subframes) / fps
        }
        var seconds = 0.0
        for (i, part) in components.enumerated() {
            guard let n = Double(part), n.isFinite, n >= 0, i == 0 || n < 60 else { return nil }
            seconds = seconds * 60 + n
        }
        let result = (seconds + fraction) * (unit?.1 ?? 1)
        return result.isFinite ? result : nil
    }
}

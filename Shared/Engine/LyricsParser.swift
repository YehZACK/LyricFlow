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
                    var combined = ""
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

            for m in matches {
                let timestamp = extractTime(from: nsLine, match: m)
                rawEntries.append((timestamp, plainText, parsedWords))
            }
        }

        rawEntries.sort { $0.time < $1.time }

        // Merge duplicate timestamps (commonly used for bilingual LRC: line 1 original, line 2 translation)
        var merged: [(time: TimeInterval, text: String, translation: String?, words: [LyricWord])] = []
        for entry in rawEntries {
            if let last = merged.last, abs(last.time - entry.time) < 0.05 {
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
                startTime: item.time,
                endTime: nextStart,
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
    var lines: [LyricLine] = []

    private var inParagraph = false
    private var pBegin: TimeInterval = 0
    private var pEnd: TimeInterval = 0
    private var pText = ""
    private var currentWords: [LyricWord] = []

    private var inSpan = false
    private var spanBegin: TimeInterval = 0
    private var spanEnd: TimeInterval = 0
    private var spanText = ""

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        if elementName == "p" {
            guard let start = parseTTMLTime(attributeDict["begin"]) else { return }
            inParagraph = true
            pBegin = start
            pEnd = parseTTMLTime(attributeDict["end"]) ?? 0
            pText = ""
            currentWords = []
        } else if elementName == "span", inParagraph {
            inSpan = true
            spanBegin = parseTTMLTime(attributeDict["begin"]) ?? -1
            spanEnd = parseTTMLTime(attributeDict["end"]) ?? -1
            spanText = ""
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if inSpan {
            spanText += string
        } else if inParagraph {
            pText += string
        }
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        if elementName == "span", inSpan {
            inSpan = false
            let cleaned = spanText
            if !cleaned.isEmpty {
                if spanBegin >= 0, spanEnd > spanBegin {
                    currentWords.append(LyricWord(startTime: spanBegin, endTime: spanEnd, text: cleaned))
                }
                pText += cleaned
            }
        } else if elementName == "p", inParagraph {
            inParagraph = false
            let finalText = pText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !finalText.isEmpty {
                let end = pEnd > pBegin ? pEnd : pBegin + 4.0
                lines.append(LyricLine(startTime: pBegin, endTime: end, text: finalText, words: currentWords))
            }
        }
    }

    private func parseTTMLTime(_ value: String?) -> TimeInterval? {
        guard var value = value?.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
        let milliseconds = value.hasSuffix("ms")
        if milliseconds { value.removeLast(2) }
        else if value.hasSuffix("s") { value.removeLast() }
        let components = value.split(separator: ":", omittingEmptySubsequences: false)
        guard (1...3).contains(components.count) else { return nil }
        var seconds = 0.0
        for part in components {
            guard let number = Double(part), number.isFinite, number >= 0 else { return nil }
            seconds = seconds * 60 + number
        }
        return milliseconds ? seconds / 1000 : seconds
    }
}

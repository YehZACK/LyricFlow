import Foundation

/// Match tokens monotonically in the untouched source. Never search translated
/// strings, and never divide a composed character at a UTF-16 boundary.
struct WordSweep {
    struct Cue {
        let range: NSRange
        let start: Double
        let end: Double

        func progress(_ t: Double) -> Double {
            min(1, max(0, (t - start) / (end - start)))
        }

        func fragmentProgress(_ t: Double, preceding: Double, width: Double, total: Double) -> Double {
            guard width > 0 else { return 0 }
            return min(1, max(0, (progress(t) * total - preceding) / width))
        }
    }

    static func cues(line: LyricLine, displayed: String) -> [Cue] {
        guard !line.words.isEmpty, displayed.count == line.text.count else { return [] }
        var cursor = line.text.startIndex
        var target = displayed.startIndex
        var matches: [(Int, LyricWord)] = []
        for word in line.words {
            let token = word.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !token.isEmpty else { continue }
            guard word.endTime > word.startTime, word.endTime.isFinite,
                  let found = line.text.range(of: token, range: cursor..<line.text.endIndex) else { return [] }
            let start = displayed.index(target, offsetBy: line.text.distance(from: cursor, to: found.lowerBound))
            matches.append((matches.isEmpty ? 0 : start.utf16Offset(in: displayed), word))
            cursor = found.upperBound
            target = displayed.index(start, offsetBy: token.count)
        }
        return matches.indices.map { i in
            let (offset, word) = matches[i]
            let limit = i + 1 < matches.count ? matches[i + 1].0 : displayed.utf16.count
            return Cue(range: NSRange(location: offset, length: limit - offset),
                       start: word.startTime, end: word.endTime)
        }
    }
}

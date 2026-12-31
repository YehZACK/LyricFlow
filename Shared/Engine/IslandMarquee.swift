import Foundation
import CoreGraphics

/// Two text windows separated by the camera. Each Chinese glyph costs two units.
struct IslandMarquee {
    struct Page: Equatable {
        let time: Double
        let left: String
        let right: String
    }
    let pages: [Page]
    private let charTimes: [Double]
    private let startTime: Double
    private let endTime: Double

    init(_ line: LyricLine, until end: Double) {
        let text = Array(line.text.trimmingCharacters(in: .whitespacesAndNewlines))
        let start = line.startTime
        let span = max(0.1, end - start)
        self.startTime = start
        self.endTime = max(start + 0.1, end)
        var times = text.indices.map { start + span * Double($0) / Double(max(1, text.count)) }
        // Align tags to the original text even if TTML discarded spaces.
        var cursor = 0
        var last = start
        var matched = times
        for word in line.words {
            let token = Array(word.text.trimmingCharacters(in: .whitespacesAndNewlines))
            guard !token.isEmpty else { continue }
            while cursor < text.count && text[cursor].isWhitespace { cursor += 1 }
            guard word.startTime >= last, word.startTime < end,
                  text[cursor...].starts(with: token) else { break }
            last = word.startTime
            for i in token.indices {
                let duration = min(end, max(last, word.endTime)) - last
                matched[cursor + i] = last + duration * Double(i) / Double(token.count)
            }
            cursor += token.count
        }
        if cursor == text.count { times = matched }
        func chunk(_ from: Int) -> (String, Int) {
            var i = from
            var budget = 10
            var boundary = from
            while i < text.count {
                budget -= text[i].isASCII ? 1 : 2
                if budget < 0 { break }
                if text[i].isWhitespace { boundary = i }
                i += 1
            }
            if i < text.count, !text[i].isWhitespace, boundary >= from + 4 { i = boundary }
            let value = String(text[from..<i]).trimmingCharacters(in: .whitespaces)
            while i < text.count && text[i].isWhitespace { i += 1 }
            return (value, i)
        }
        var result: [Page] = []
        var index = 0
        while index < text.count {
            let (left, next) = chunk(index)
            let (right, finish) = chunk(next)
            let time = index == 0 ? start : times[index]
            if result.isEmpty || time > result.last!.time {
                result.append(Page(time: time, left: left, right: right))
            }
            if finish == text.count { break }
            index = next
        }
        pages = result
        charTimes = times
    }

    func page(at position: Double) -> Page? {
        pages.last { $0.time <= position } ?? pages.first
    }

    /// Continuous normalized scroll progress [0, 1] across the line for smooth Dynamic Island marquee glide.
    func progress(at position: Double) -> Double {
        let span = max(0.1, endTime - startTime)
        if position <= startTime { return 0 }
        if position >= endTime { return 1 }
        if charTimes.count > 1 {
            if let idx = charTimes.lastIndex(where: { $0 <= position }) {
                let current = charTimes[idx]
                let next = idx + 1 < charTimes.count ? charTimes[idx + 1] : endTime
                let frac = next > current ? min(1, max(0, (position - current) / (next - current))) : 0
                return min(1, max(0, (Double(idx) + frac) / Double(charTimes.count)))
            }
        }
        return min(1, max(0, (position - startTime) / span))
    }

    /// Deterministic width estimate in points for 12pt semibold single-line text inside the compact island.
    static func estimatedWidth(of text: String) -> CGFloat {
        var total: CGFloat = 0
        for ch in text {
            if ch.isWhitespace {
                total += 3.6
            } else if ch.isASCII {
                if ch.isUppercase || ch == "m" || ch == "w" {
                    total += 8.2
                } else if ch == "i" || ch == "l" || ch == "I" || ch == "'" || ch == "." || ch == "," || ch == "!" {
                    total += 3.8
                } else {
                    total += 6.6
                }
            } else {
                total += 12.6
            }
        }
        return total
    }
}

#if os(iOS)
import ActivityKit
struct AurisLyrics: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let title: String
        let line: String
        let translation: String?
        let left: String
        let right: String
        let playing: Bool
        let index: Int
        let progress: Double
        let stepSeconds: Double
        let artworkRev: Int
    }
}
#endif

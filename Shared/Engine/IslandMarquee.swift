import Foundation

/// Two text windows separated by the camera. Each Chinese glyph costs two units.
struct IslandMarquee {
    struct Page: Equatable {
        let time: Double
        let left: String
        let right: String
    }
    let pages: [Page]

    init(_ line: LyricLine, until end: Double) {
        let text = Array(line.text.trimmingCharacters(in: .whitespacesAndNewlines))
        let start = line.startTime
        let span = max(0.1, end - start)
        var times = text.indices.map { start + span * Double($0) / Double(text.count) }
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
    }

    func page(at position: Double) -> Page? {
        pages.last { $0.time <= position } ?? pages.first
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
    }
}
#endif

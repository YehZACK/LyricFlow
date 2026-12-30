import Foundation

/// Each segment fits one side of the camera cutout. The wide layout reads
/// across both sides. Splitting by Character keeps composed glyphs intact.
struct IslandMarquee {
    let wide: Bool
    let fontSize: CGFloat
    let width: CGFloat
    let segments: [String]

    init(text: String, widthMode: String, fontMode: String,
         measure: (String, CGFloat) -> CGFloat) {
        let size: CGFloat = fontMode == "large" ? 14 : (fontMode == "small" ? 11 : 12.5)
        let limit: CGFloat = widthMode == "max" ? 86 : 64
        wide = widthMode == "max"
        width = limit
        fontSize = size

        var parts = [String]()
        var part = ""
        for word in text.split(whereSeparator: { $0.isWhitespace }) {
            let combined = part.isEmpty ? String(word) : part + " " + word
            if measure(combined, size) <= limit {
                part = combined
                continue
            }
            if !part.isEmpty { parts.append(part) }
            part = ""
            for glyph in word {
                let candidate = part + String(glyph)
                if !part.isEmpty && measure(candidate, size) > limit {
                    parts.append(part)
                    part = ""
                }
                part.append(glyph)
            }
        }
        if !part.isEmpty { parts.append(part) }
        segments = parts.isEmpty ? [""] : parts
    }

    var pageCount: Int { wide ? (segments.count + 1) / 2 : segments.count }

    func page(_ index: Int) -> (leading: String, trailing: String) {
        let start = min(max(0, index), pageCount - 1) * (wide ? 2 : 1)
        return (segments[start], wide && start + 1 < segments.count ? segments[start + 1] : "")
    }

    // Smooth sliding character window for Dynamic Island marquee (pure text, no artwork).
    // Uses a throttled playback-clock step so pause/seek stay accurate and ActivityKit isn't flooded.
    func step(elapsed: TimeInterval, duration: TimeInterval) -> Int {
        guard pageCount > 1, elapsed.isFinite, duration.isFinite else { return 0 }
        let interval = max(0.75, min(1.6, duration / Double(pageCount)))
        return Int(min(Double(pageCount - 1), max(0, elapsed / interval)))
    }
}

#if os(iOS)
import UIKit
extension IslandMarquee {
    init(text: String, widthMode: String, fontMode: String) {
        self.init(text: text, widthMode: widthMode, fontMode: fontMode) { string, size in
            let font = UIFont.systemFont(ofSize: size, weight: .semibold)
            return ceil((string as NSString).size(withAttributes: [.font: font]).width)
        }
    }
}
#endif

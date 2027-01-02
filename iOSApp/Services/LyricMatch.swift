import Foundation

struct LyricMatch {
    struct Artist: Decodable { let name: String? }

    private static func normalized(_ value: String) -> String {
        let folded = value.folding(options: [.caseInsensitive, .widthInsensitive],
                                   locale: Locale(identifier: "en_US_POSIX"))
        let text = folded.applyingTransform(StringTransform("Hant-Hans"), reverse: false) ?? folded
        return text.components(separatedBy: CharacterSet.alphanumerics.inverted).joined()
    }

    // Strip guest credits only. Live, acoustic and remix labels identify versions.
    static func base(_ value: String) -> String {
        value.replacingOccurrences(of: #"(?i)\s*[\(（\[]\s*(?:feat(?:uring)?|ft)\.?\s+[^\)）\]]+[\)）\]]|\s+(?:feat(?:uring)?|ft)\.?\s+.*$"#,
            with: "", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func artists(_ input: String) -> [String] {
        let separated = base(input).replacingOccurrences(of: #"(?i)\s+(?:&|x|×|with|/)\s+|[,、，;；]\s*"#,
            with: "|", options: .regularExpression)
        return separated.split(separator: "|").map { normalized(String($0)) }.filter { !$0.isEmpty }
    }

    private static func guest(_ name: String) -> String? {
        guard let range = name.range(of: #"(?i)\b(?:feat(?:uring)?|ft)\.?\s+[^\)）\]]+"#, options: .regularExpression) else { return nil }
        return normalized(String(name[range]).replacingOccurrences(of: #"(?i)^(?:feat(?:uring)?|ft)\.?\s+"#, with: "", options: .regularExpression))
    }
    private let guestName: String?
    private let performers: [String]
    private let title: String
    private let artist: String
    private let duration: Double

    init(title: String, artist: String, duration: Double) {
        self.title = Self.normalized(Self.base(title))
        self.guestName = Self.guest(title)
        self.performers = Self.artists(artist)
        self.artist = Self.normalized(artist)
        self.duration = duration
    }

    func accepts(_ name: String?, _ performer: String?, _ seconds: Double) -> Bool {
        guard !title.isEmpty, !artist.isEmpty, duration > 0, seconds > 0,
              abs(duration - seconds) <= 3, let name, let performer else { return false }
        guard Self.normalized(Self.base(name)) == title else { return false }
        if let guestName, let other = Self.guest(name), guestName != other { return false }
        if Self.normalized(performer) == artist { return true }
        let other = Self.artists(performer)
        guard let primary = performers.first, other.first == primary else { return false }
        return performers == other || (primary.count >= 2 && (performers.count == 1 || other.count == 1))
    }

    // Only trust records whose identity came from the provider. Older NetEase
    // caches stored the query artist, and some old durations were guesses.
    func verified(_ doc: LyricsDocument) -> Bool {
        guard ["lrclib", "netease", "qq", "kugou", "kuwo", "catalog", "spotify", "aligned"].contains(where: { doc.id.hasPrefix("verified_\($0)_") }),
              accepts(doc.trackTitle, doc.artist, doc.duration),
              doc.isSynced, doc.hasDisplayableLyrics else { return false }
        return doc.vocalLines.allSatisfy { $0.startTime.isFinite && $0.startTime >= 0 && $0.startTime <= duration + 1 }
    }

    static func sameBody(_ a: LyricsDocument, _ b: LyricsDocument) -> Bool {
        normalized(a.lines.map(\.comparisonText).joined()) == normalized(b.lines.map(\.comparisonText).joined())
    }

    func filter(_ candidates: [LyricsDocument]) -> [LyricsDocument] {
        let trusted = candidates.filter { verified($0) }
        guard !trusted.isEmpty else { return [] }
        // TTML from a text-only endpoint echoes the search parameters. Use its
        // word timing only if the full original text matches a verified record.
        func body(_ doc: LyricsDocument) -> String {
            Self.normalized(doc.lines.map(\.comparisonText).joined())
        }
        let texts = Set(trusted.map(body).filter { $0.count >= 16 })
        return candidates.filter { doc in
            if doc.id.hasPrefix("betterlyrics_") {
                return !texts.isEmpty && texts.contains(body(doc))
                    && doc.vocalLines.allSatisfy { $0.startTime.isFinite && $0.startTime >= 0 && $0.startTime <= duration + 1 }
            }
            return trusted.contains { $0.id == doc.id }
        }
    }
}

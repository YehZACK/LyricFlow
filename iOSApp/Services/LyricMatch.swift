import Foundation

struct LyricMatch {
    struct Artist: Decodable { let name: String? }

    private static func normalized(_ value: String) -> String {
        let folded = value.folding(options: [.caseInsensitive, .widthInsensitive],
                                   locale: Locale(identifier: "en_US_POSIX"))
        let text = folded.applyingTransform(StringTransform("Hant-Hans"), reverse: false) ?? folded
        return text.components(separatedBy: CharacterSet.alphanumerics.inverted).joined()
    }

    private let title: String
    private let artist: String
    private let duration: Double

    init(title: String, artist: String, duration: Double) {
        self.title = Self.normalized(title)
        self.artist = Self.normalized(artist)
        self.duration = duration
    }

    func accepts(_ name: String?, _ performer: String?, _ seconds: Double) -> Bool {
        guard !title.isEmpty, !artist.isEmpty, duration > 0, seconds > 0,
              abs(duration - seconds) <= 3, let name, let performer else { return false }
        return Self.normalized(name) == title && Self.normalized(performer) == artist
    }

    // Only trust records whose identity came from the provider. Older NetEase
    // caches stored the query artist, and some old durations were guesses.
    func verified(_ doc: LyricsDocument) -> Bool {
        guard doc.id.hasPrefix("verified_lrclib_") || doc.id.hasPrefix("verified_netease_"),
              accepts(doc.trackTitle, doc.artist, doc.duration),
              doc.isSynced, doc.hasDisplayableLyrics else { return false }
        return doc.lines.allSatisfy { $0.startTime.isFinite && $0.startTime <= duration + 1 }
    }

    func filter(_ candidates: [LyricsDocument]) -> [LyricsDocument] {
        let trusted = candidates.filter { verified($0) }
        guard !trusted.isEmpty else { return [] }
        // TTML from a text-only endpoint echoes the search parameters. Use its
        // word timing only if the full original text matches a verified record.
        func body(_ doc: LyricsDocument) -> String {
            Self.normalized(doc.lines.map(\.text).joined())
        }
        let texts = Set(trusted.map(body).filter { $0.count >= 16 })
        return candidates.filter { doc in
            if doc.id.hasPrefix("betterlyrics_") {
                return !texts.isEmpty && texts.contains(body(doc))
                    && doc.lines.allSatisfy { $0.startTime.isFinite && $0.startTime <= duration + 1 }
            }
            return trusted.contains { $0.id == doc.id }
        }
    }
}

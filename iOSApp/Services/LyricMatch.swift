import Foundation

struct LyricMatch {
    struct Artist: Decodable { let name: String? }

    private static func normalized(_ value: String) -> String {
        let folded = value.folding(options: [.caseInsensitive, .widthInsensitive],
                                   locale: Locale(identifier: "en_US_POSIX"))
        let text = folded.utf8.allSatisfy { $0 < 128 } ? folded :
            (folded.applyingTransform(StringTransform("Hant-Hans"), reverse: false) ?? folded)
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
    private let album: String
    private let edition: Set<String>

    // Match edition qualifiers in the release as well as the track. Do not
    // treat words such as "live" in the middle of a song title as suffixes.
    private static func editions(_ text: String) -> Set<String> {
        let folded = text.lowercased()
        let tags = ["radio", "single", "live", "slowed", "sped up", "acoustic", "remix", "demo", "remaster", "instrumental"]
        return Set(tags.filter { tag in
            folded.range(of: #"(?:^|[\[\(（–—-]\s*)"# + tag + #"(?:ed)?\b"#, options: .regularExpression) != nil
        })
    }

    static let revision = 39
    func usableCache(_ doc: LyricsDocument) -> Bool {
        doc.timingRevision == Self.revision && verified(doc)
    }


    init(title: String, artist: String, duration: Double, album: String = "") {
        self.album = Self.normalized(album)
        self.edition = Self.editions(album).union(Self.editions(title))
        self.title = Self.normalized(Self.base(title))
        self.guestName = Self.guest(title)
        self.performers = Self.artists(artist)
        self.artist = Self.normalized(artist)
        self.duration = duration
    }

    func accepts(_ name: String?, _ performer: String?, _ seconds: Double) -> Bool {
        guard !title.isEmpty, !artist.isEmpty, duration.isFinite, seconds.isFinite, duration > 0, seconds > 0,
              abs(duration - seconds) <= 2, let name, let performer else { return false }
        guard Self.normalized(Self.base(name)) == title else { return false }
        if let guestName, let other = Self.guest(name), guestName != other { return false }
        if Self.normalized(performer) == artist { return true }
        let other = Self.artists(performer)
        guard let primary = performers.first, other.first == primary else { return false }
        return performers == other || (primary.count >= 2 && (performers.count == 1 || other.count == 1))
    }

    func acceptsRelease(_ release: String?) -> Bool {
        guard let release, !release.isEmpty, Self.normalized(release) != album else { return true }
        let other = Self.editions(release)
        if other.isEmpty { return !edition.contains("single") || album.isEmpty }
        return other.isSubset(of: edition)
    }

    static func albumRank(_ doc: LyricsDocument, requested: String) -> Int {
        guard !requested.isEmpty else { return 0 }
        if doc.id.hasPrefix("verified_spotify_") { return 0 }
        guard let release = doc.releaseAlbum, !release.isEmpty else { return 1 }
        return normalized(release) == normalized(requested) ? 0 : 2
    }

    // Compare cue positions at matching offsets in the complete normalized
    // text. This tolerates different line wraps and repeated choruses.
    struct Anchors {
        let body: String
        let times: [Int: Double]
        init(_ doc: LyricsDocument) {
            var text = "", index = 0, starts: [Int: Double] = [:]
            for line in doc.lines {
                let piece = LyricMatch.normalized(line.comparisonText)
                guard !piece.isEmpty else { continue }
                starts[index] = line.words.first?.startTime ?? line.startTime
                text += piece
                index += piece.count
            }
            body = text
            times = starts
        }

        func agrees(with other: Self) -> Bool {
            guard body == other.body, !body.isEmpty else { return false }
            let gaps = times.compactMap { index, value in other.times[index].map { abs($0 - value) } }.sorted()
            let minimum = min(3, max(times.count, other.times.count))
            guard minimum > 0, gaps.count >= minimum, gaps.count * 3 >= min(times.count, other.times.count) else { return false }
            return gaps[gaps.count / 2] <= 0.75 && gaps[(gaps.count * 9 - 1) / 10] <= 1.4
        }
    }

    private func validTimeline(_ doc: LyricsDocument) -> Bool {
        var previous = -1.0
        for line in doc.lines {
            guard line.startTime >= previous else { return false }
            previous = line.startTime
        }
        return doc.vocalLines.allSatisfy { line in
            guard line.startTime.isFinite, line.startTime >= 0, line.startTime < duration + 0.5,
                  line.endTime.isFinite, line.endTime > line.startTime else { return false }
            var prior = line.startTime - 0.5
            for word in line.words {
                guard word.startTime >= 0, word.startTime >= prior, word.endTime > word.startTime,
                      word.endTime <= duration + 2 else { return false }
                prior = word.startTime
            }
            return true
        }
    }

    // Only trust records whose identity came from the provider. Older NetEase
    // caches stored the query artist, and some old durations were guesses.
    func verified(_ doc: LyricsDocument) -> Bool {
        guard ["lrclib", "netease", "qq", "kugou", "kuwo", "catalog", "spotify", "aligned"].contains(where: { doc.id.hasPrefix("verified_\($0)_") }),
              accepts(doc.trackTitle, doc.artist, doc.duration),
              acceptsRelease(doc.releaseAlbum), doc.isSynced, doc.hasDisplayableLyrics else { return false }
        return validTimeline(doc)
    }

    static func sameBody(_ a: LyricsDocument, _ b: LyricsDocument) -> Bool {
        normalized(a.lines.map(\.comparisonText).joined()) == normalized(b.lines.map(\.comparisonText).joined())
    }

    func filter(_ candidates: [LyricsDocument]) -> [LyricsDocument] {
        let trusted = candidates.filter { verified($0) }
        guard !trusted.isEmpty else { return [] }
        // TTML from a text-only endpoint echoes the search parameters. Use its
        // word timing only if the full original text matches a verified record.
        guard candidates.contains(where: { $0.id.hasPrefix("betterlyrics_") }) else { return trusted }
        let references = trusted.map(Anchors.init).filter { $0.body.count >= 16 }
        return candidates.filter { doc in
            guard doc.id.hasPrefix("betterlyrics_") else { return verified(doc) }
            guard doc.isSynced, validTimeline(doc) else { return false }
            let submitted = Anchors(doc)
            return references.contains { submitted.agrees(with: $0) }
        }
    }
}

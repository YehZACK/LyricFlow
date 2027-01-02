import Foundation
#if canImport(SwiftData)
import SwiftData
#endif

public enum MusicSource: String, Codable, CaseIterable, Sendable {
    case appleMusic = "Apple Music"
    case spotify = "Spotify"
    case shazam = "識歌模式"
}

public struct LyricWord: Codable, Hashable, Sendable {
    public let startTime: TimeInterval
    public let endTime: TimeInterval
    public let text: String

    public init(startTime: TimeInterval, endTime: TimeInterval, text: String) {
        self.startTime = startTime
        self.endTime = endTime
        self.text = text
    }
}

/// Optional on legacy JSON and LRC lines. TTML explicitly distinguishes a
/// backing vocal from a second singer, even when they overlap in time.
public struct LyricVoice: Codable, Hashable, Sendable {
    public let agent: String?
    public let secondary: Bool
    public let background: Bool
}

public struct LyricLine: Codable, Hashable, Identifiable, Sendable {
    public let id: UUID
    public let startTime: TimeInterval
    public let endTime: TimeInterval
    public let text: String
    public var translatedText: String?
    public let words: [LyricWord]
    public let voice: LyricVoice?
    /// Other voices inside this paragraph. They never advance the main cursor.
    public var companions: [LyricLine]?
    /// Original document order for full-text validation of interleaved voices.
    public let sourceText: String?
    var comparisonText: String { sourceText ?? text }
    var hasWordTiming: Bool { !words.isEmpty || companions?.contains { !$0.words.isEmpty } == true }

    func isSinging(at position: TimeInterval) -> Bool {
        position >= startTime && position < endTime
    }

    public init(
        id: UUID = UUID(),
        startTime: TimeInterval,
        endTime: TimeInterval,
        text: String,
        translatedText: String? = nil,
        words: [LyricWord] = [],
        voice: LyricVoice? = nil,
        companions: [LyricLine]? = nil,
        sourceText: String? = nil
    ) {
        self.id = id
        self.startTime = startTime
        self.endTime = endTime
        self.text = text
        self.translatedText = translatedText
        self.words = words
        self.voice = voice
        self.companions = companions
        self.sourceText = sourceText
    }
}

public struct LyricsDocument: Codable, Hashable, Sendable {
    public let id: String
    public let trackTitle: String
    public let artist: String
    public let duration: TimeInterval
    public var releaseAlbum: String?
    public var timingRevision: Int?
    public let sourceName: String
    public var lines: [LyricLine]
    public let isSynced: Bool
    public let isInstrumental: Bool

    public init(
        id: String,
        trackTitle: String,
        artist: String,
        duration: TimeInterval,
        releaseAlbum: String? = nil,
        sourceName: String,
        lines: [LyricLine],
        isSynced: Bool,
        isInstrumental: Bool = false
    ) {
        self.id = id
        self.trackTitle = trackTitle
        self.artist = artist
        self.duration = duration
        self.releaseAlbum = releaseAlbum
        self.sourceName = sourceName
        self.lines = lines
        self.isSynced = isSynced
        self.isInstrumental = isInstrumental
    }

    /// Classify the original words across the whole track, ignoring punctuation
    /// and time codes. Kana and Hangul distinguish mixed Japanese/Korean lyrics.
    var isChineseSong: Bool {
        var han = 0, other = 0, kanaOrHangul = 0
        var chineseLines = 0, writtenLines = 0
        for line in lines {
            var characters = 0, ideographs = 0
            for scalar in line.comparisonText.unicodeScalars where CharacterSet.letters.contains(scalar) {
                characters += 1
                switch scalar.value {
                case 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF, 0x20000...0x323AF:
                    ideographs += 1
                case 0x3040...0x30FF, 0xFF66...0xFF9F, 0xAC00...0xD7AF, 0x1100...0x11FF, 0x3130...0x318F:
                    kanaOrHangul += 1
                default: break
                }
            }
            guard characters > 0 else { continue }
            han += ideographs
            other += characters - ideographs
            writtenLines += 1
            if ideographs * 2 >= characters { chineseLines += 1 }
        }
        guard han > 0, kanaOrHangul * 20 < han + other else { return false }
        return han * 100 >= (han + other) * 35 || chineseLines * 2 > writtenLines
    }

    var vocalLines: [LyricLine] {
        lines.flatMap { [$0] + ($0.companions ?? []) }
    }

    /// Only update translated text, retaining timing, roles and stable row IDs.
    func updatingTranslations(_ values: [UUID: String], clear: Bool = false) -> Self {
        var copy = self
        for i in lines.indices {
            let line = lines[i]
            if clear || values[line.id] != nil { copy.lines[i].translatedText = values[line.id] }
            if var parts = line.companions {
                for j in parts.indices {
                    let id = parts[j].id
                    if clear || values[id] != nil { parts[j].translatedText = values[id] }
                }
                copy.lines[i].companions = parts
            }
        }
        return copy
    }

    var originalIfChinese: Self {
        guard isChineseSong, vocalLines.contains(where: { $0.translatedText != nil }) else { return self }
        return updatingTranslations([:], clear: true)
    }

    /// Decide from the whole song so intros and instrumental breaks keep the lyric view.
    var hasDisplayableLyrics: Bool {
        !isInstrumental && lines.contains { line in
            !line.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    public static func instrumental(title: String, artist: String, duration: TimeInterval) -> LyricsDocument {
        LyricsDocument(
            id: "instrumental_\(title)_\(artist)",
            trackTitle: title,
            artist: artist,
            duration: duration,
            sourceName: "純音樂標記",
            lines: [],
            isSynced: false,
            isInstrumental: true
        )
    }
}

/// Anchor-based playback snapshot: eliminates timer drift across track switches.
public struct PlaybackSnapshot: Codable, Hashable, Sendable {
    public let trackID: String
    public let storeID: String?
    public let title: String
    public let artist: String
    public let album: String
    public let duration: TimeInterval
    /// Absolute wall-clock timestamp representing playback position == 0.0s.
    public let trackStartDate: Date
    /// Frozen playback position when paused.
    public let pausedPosition: TimeInterval
    public let isPlaying: Bool
    public let source: MusicSource
    public let artworkURLString: String?
    public let updatedAt: Date

    public init(
        trackID: String,
        storeID: String? = nil,
        title: String,
        artist: String,
        album: String = "",
        duration: TimeInterval,
        currentPosition: TimeInterval,
        networkRTT: TimeInterval = 0,
        isPlaying: Bool,
        source: MusicSource,
        artworkURLString: String? = nil,
        referenceDate: Date = Date()
    ) {
        self.trackID = trackID
        self.storeID = storeID
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        let compensatedPosition = max(0, currentPosition + (isPlaying ? networkRTT / 2.0 : 0))
        self.trackStartDate = referenceDate.addingTimeInterval(-compensatedPosition)
        self.pausedPosition = compensatedPosition
        self.isPlaying = isPlaying
        self.source = source
        self.artworkURLString = artworkURLString
        self.updatedAt = referenceDate
    }

    public func currentPosition(at date: Date = Date(), offsetMs: Double = 0) -> TimeInterval {
        let base = isPlaying ? date.timeIntervalSince(trackStartDate) : pausedPosition
        return max(0, base + (offsetMs / 1000.0))
    }
}

#if canImport(SwiftData)
/// Per-track local preferences: solves repeated instrumental searches, manual offset memory, and locked lyric versions.
@Model
public final class TrackPreference {
    @Attribute(.unique) public var trackKey: String
    public var isInstrumental: Bool
    public var isFavorite: Bool
    public var offsetMilliseconds: Double
    public var lockedLyricID: String?
    public var cachedLyricsJSON: Data?
    public var updatedAt: Date

    public init(
        trackKey: String,
        isInstrumental: Bool = false,
        isFavorite: Bool = false,
        offsetMilliseconds: Double = 0,
        lockedLyricID: String? = nil,
        cachedLyricsJSON: Data? = nil,
        updatedAt: Date = Date()
    ) {
        self.trackKey = trackKey
        self.isInstrumental = isInstrumental
        self.isFavorite = isFavorite
        self.offsetMilliseconds = offsetMilliseconds
        self.lockedLyricID = lockedLyricID
        self.cachedLyricsJSON = cachedLyricsJSON
        self.updatedAt = updatedAt
    }
}

#endif

public struct AudioRouteProfile: Codable, Hashable, Identifiable, Sendable {
    public var id: String { routeUID }
    public let routeUID: String
    public let displayName: String
    public var offsetMilliseconds: Double

    public init(routeUID: String, displayName: String, offsetMilliseconds: Double = 0) {
        self.routeUID = routeUID
        self.displayName = displayName
        self.offsetMilliseconds = offsetMilliseconds
    }
}

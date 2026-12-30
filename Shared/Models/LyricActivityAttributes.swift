import Foundation

#if canImport(ActivityKit) && os(iOS)
import ActivityKit

public struct LyricActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable, Sendable {
        public var trackTitle: String
        public var artist: String
        public var previousLine: String?
        public var previousTranslatedLine: String?
        public var currentLine: String
        public var translatedLine: String?
        public var nextLine: String?
        public var nextTranslatedLine: String?
        public var isPlaying: Bool
        public var progress: Double
        public var themeID: String
        // Preserve coding keys so live activities survive an app update.
        public var islandWidthMode: String
        public var islandFontSize: String
        public var useArtworkColor: Bool
        public var showIslandTranslation: Bool
        public var showLockTranslation: Bool
        public var tintHex: String?
        // Optional so existing activities can still decode after an upgrade.
        public var lineIndex: Int?
        public var marqueeStep: Int?
        public var nextLineDate: Date?
        public var hideDynamicIsland: Bool? = true
        public var compatibilityGlass: Bool?

        // Relative to nextLineDate, so small changes to the playback anchor
        // do not invalidate the entire buffer. These cues do not schedule wakes.
        public struct Cue: Codable, Hashable, Sendable {
            let delay: TimeInterval
            let text: String
            let translation: String?
        }
        public var upcoming: [Cue]?

        mutating func buffer(_ cues: [Cue]) {
            upcoming = nil
            guard isPlaying, nextLineDate != nil, nextLine != nil else { return }
            let encoder = JSONEncoder()
            guard let base = try? encoder.encode(self) else { return }
            var remaining = 3600 - base.count - 32
            var accepted = [Cue]()
            for cue in cues.prefix(24) {
                guard let data = try? encoder.encode(cue), data.count + 1 <= remaining else { break }
                accepted.append(cue)
                remaining -= data.count + 1
            }
            if !accepted.isEmpty { upcoming = accepted }
        }

        public func displayed(isStale: Bool, at now: Date = Date()) -> Self {
            guard isPlaying, let boundary = nextLineDate, let nextLine,
                  isStale || now >= boundary else { return self }
            var copy = self
            copy.previousLine = currentLine
            copy.previousTranslatedLine = translatedLine
            copy.currentLine = nextLine
            copy.translatedLine = nextTranslatedLine
            copy.lineIndex = (lineIndex ?? -1) + 1
            let elapsed = now.timeIntervalSince(boundary)
            for cue in upcoming ?? [] {
                guard cue.delay <= elapsed else { break }
                copy.currentLine = cue.text
                copy.translatedLine = cue.translation
                copy.lineIndex = (copy.lineIndex ?? 0) + 1
            }
            copy.upcoming = nil
            copy.nextLine = nil
            copy.nextTranslatedLine = nil
            copy.nextLineDate = nil
            copy.marqueeStep = 0
            return copy
        }

        public init(
            trackTitle: String,
            artist: String,
            previousLine: String? = nil,
            previousTranslatedLine: String? = nil,
            currentLine: String,
            translatedLine: String? = nil,
            nextLine: String? = nil,
            nextTranslatedLine: String? = nil,
            isPlaying: Bool,
            progress: Double = 0,
            themeID: String = "glass",
            islandWidthMode: String = "standard",
            islandFontSize: String = "standard",
            useArtworkColor: Bool = true,
            showIslandTranslation: Bool = false,
            showLockTranslation: Bool = true,
            tintHex: String? = nil
        ) {
            self.trackTitle = trackTitle
            self.artist = artist
            self.previousLine = previousLine
            self.previousTranslatedLine = previousTranslatedLine
            self.currentLine = currentLine
            self.translatedLine = translatedLine
            self.nextLine = nextLine
            self.nextTranslatedLine = nextTranslatedLine
            self.isPlaying = isPlaying
            self.progress = progress
            self.themeID = themeID
            self.islandWidthMode = islandWidthMode
            self.islandFontSize = islandFontSize
            self.useArtworkColor = useArtworkColor
            self.showIslandTranslation = showIslandTranslation
            self.showLockTranslation = showLockTranslation
            self.tintHex = tintHex
        }
    }

    public var sourceName: String

    public init(sourceName: String) {
        self.sourceName = sourceName
    }
}
#endif

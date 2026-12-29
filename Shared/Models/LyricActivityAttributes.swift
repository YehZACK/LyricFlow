import Foundation

#if canImport(ActivityKit) && os(iOS)
import ActivityKit

public struct LyricActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable, Sendable {
        public var trackTitle: String
        public var artist: String
        public var currentLine: String
        public var translatedLine: String?
        public var nextLine: String?
        public var isPlaying: Bool
        public var progress: Double
        public var themeID: String

        public init(
            trackTitle: String,
            artist: String,
            currentLine: String,
            translatedLine: String? = nil,
            nextLine: String? = nil,
            isPlaying: Bool,
            progress: Double = 0,
            themeID: String = "midnight"
        ) {
            self.trackTitle = trackTitle
            self.artist = artist
            self.currentLine = currentLine
            self.translatedLine = translatedLine
            self.nextLine = nextLine
            self.isPlaying = isPlaying
            self.progress = progress
            self.themeID = themeID
        }
    }

    public var sourceName: String

    public init(sourceName: String) {
        self.sourceName = sourceName
    }
}
#endif

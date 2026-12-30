import Foundation

@main struct LyricsAvailabilityChecks {
    static func main() {
        func document(_ texts: [String], instrumental: Bool = false) -> LyricsDocument {
            let lines = texts.map { LyricLine(startTime: 30, endTime: 33, text: $0) }
            return LyricsDocument(id: "test", trackTitle: "", artist: "", duration: 60,
                                  sourceName: "test", lines: lines, isSynced: true,
                                  isInstrumental: instrumental)
        }
        precondition(!document([]).hasDisplayableLyrics)
        precondition(!document([" ", "\n\t"]).hasDisplayableLyrics)
        precondition(!document(["標記"], instrumental: true).hasDisplayableLyrics)
        precondition(document(["", "前奏後的文字"]).hasDisplayableLyrics)
        print("PASS empty, whitespace, instrumental and delayed first line")
    }
}

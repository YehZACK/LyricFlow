import Foundation
@main struct LanguageChecks {
    static func main() {
        func sample(_ rows: [String]) -> LyricsDocument {
            let lines = rows.map { LyricLine(startTime: 0, endTime: 1, text: $0, translatedText: "舊譯文") }
            return LyricsDocument(id: "id", trackTitle: "Title", artist: "Artist", duration: 90,
                                  sourceName: "test", lines: lines, isSynced: true)
        }
        for rows in [["這是繁體中文測試"], ["这是简体中文测试"], ["hello", "測試文字", "其他中文"],
                     Array(repeating: "oh", count: 12) + Array(repeating: "中文測試", count: 15)] {
            let doc = sample(rows)
            precondition(doc.isChineseSong)
            let display = doc.originalIfChinese
            precondition(display.lines.map(\.text) == rows && display.lines.allSatisfy { $0.translatedText == nil })
        }
        for text in ["English text", "日本語の文章です", "한국어 문장", "123 ...", ""] {
            let doc = sample([text])
            precondition(!doc.isChineseSong && doc.originalIfChinese == doc)
        }
        print("PASS original lyrics, cached translation, mixed intro, Japanese, Korean, English")
    }
}

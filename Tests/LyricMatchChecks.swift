import Foundation
@main struct LyricMatchChecks {
    static func main() {
        let policy = LyricMatch(title: "測試 (Live)", artist: "A", duration: 200)
        func sample(_ id: String, _ body: String = "sample abcdefghijklmnop") -> LyricsDocument {
            LyricsDocument(id: id, trackTitle: "测试（Live）", artist: "a", duration: 201,
                           sourceName: "Fixture", lines: [LyricLine(startTime: 3, endTime: 8, text: body)],
                           isSynced: true)
        }
        let good = sample("verified_netease_1")
        let word = sample("betterlyrics_2")
        precondition(policy.verified(good))
        precondition(!policy.accepts("測試", "A", 200))
        precondition(!policy.accepts("測試 (Live)", "B", 200))
        precondition(!policy.accepts("測試 (Live)", "A", 204))
        precondition(!policy.accepts("測試 (Live)", nil, 200))
        precondition(policy.filter([sample("netease_1"), word]).isEmpty)
        precondition(policy.filter([word, good]) == [word, good])
        precondition(policy.filter([sample("betterlyrics_3", "unrelated"), good]) == [good])
        print("PASS artist, title, version, duration, language, cache and TTML")
    }
}

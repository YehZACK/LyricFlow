import Foundation

@main struct LockBufferChecks {
    static func main() throws {
        typealias State = LyricActivityAttributes.ContentState
        let ref = Date(timeIntervalSince1970: 4000)
        var state = State(trackTitle: "test", artist: "demo", currentLine: "0",
                          nextLine: "1", nextTranslatedLine: "譯1", isPlaying: true)
        state.lineIndex = 0
        state.nextLineDate = ref
        state.buffer((2...30).map { i in
            State.Cue(delay: Double(i - 1) * 3, text: String(i), translation: "譯\(i)")
        })
        let data = try JSONEncoder().encode(state)
        let saved = try JSONDecoder().decode(State.self, from: data)
        precondition(saved.upcoming?.count == 24)
        precondition(saved.displayed(isStale: false, at: ref.addingTimeInterval(-1)) == saved)
        for second in [0, 2, 3, 10, 14, 30, 61, 72] {
            let line = second / 3 + 1
            let shown = saved.displayed(isStale: true, at: ref.addingTimeInterval(Double(second)))
            precondition(shown.lineIndex == line && shown.currentLine == String(line))
            precondition(shown.translatedLine == "譯\(line)")
        }
        let large = String(repeating: "測試", count: 50)
        state.buffer((1...24).map { State.Cue(delay: Double($0), text: large, translation: large) })
        let payload = try JSONEncoder().encode(state)
        precondition(payload.count < 3600 && state.upcoming?.isEmpty == false)
        state.isPlaying = false
        precondition(state.displayed(isStale: true, at: ref.addingTimeInterval(20)) == state)
        print("PASS delayed redraws, pause, translation, JSON budget", payload.count)
    }
}

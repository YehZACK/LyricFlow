import Foundation

@main struct WidgetPlaybackChecks {
    static func main() throws {
        let now = Date(timeIntervalSince1970: 1000)
        var lines = (1...100).map { i in
            LyricLine(startTime: Double(i * 3), endTime: Double(i * 3 + 2),
                      text: "Line \(i)", translatedText: "第\(i)句")
        }
        let art = Data([1,2,3])
        func make(_ position: Double = 0, playing: Bool = true, offset: Double = 0, translate: Bool = true) -> WidgetPlayback {
            let song = PlaybackSnapshot(trackID: "id", title: "Title", artist: "Artist",
                duration: 305, currentPosition: position, isPlaying: playing, source: .appleMusic, referenceDate: now)
            let doc = LyricsDocument(id: "lyrics", trackTitle: "Title", artist: "Artist", duration: 305,
                sourceName: "mock", lines: lines, isSynced: true)
            return WidgetPlayback(snapshot: song, lyrics: doc, totalOffsetMs: offset, showTranslation: translate, artwork: art)
        }
        let state = make()
        let data = try PropertyListEncoder().encode(state)
        let copy = try PropertyListDecoder().decode(WidgetPlayback.self, from: data)
        precondition(copy.samePresentation(as: state) && copy.artwork == art && copy.revision == state.revision)
        let cover = copy.schedule(at: now, coverOnly: true)
        precondition(cover.frames.map(\.slide) == [.cover, .ended])
        let plan = copy.schedule(at: now)
        precondition(plan.frames.count == 102 && plan.frames[0].slide == .intro)
        for i in 1...100 {
            let frame = plan.frames[i]
            precondition(frame.slide == .line(i-1) && frame.date == now.addingTimeInterval(Double(i * 3)))
            precondition(copy.schedule(at: frame.date).frames.first?.slide == frame.slide)
        }
        precondition(plan.frames.last?.slide == .ended && plan.reload == now.addingTimeInterval(305))
        precondition(make(310).schedule(at: now).frames.count == 1)
        let paused = make(48, playing: false).schedule(at: now.addingTimeInterval(100))
        precondition(paused.frames.count == 1 && paused.frames[0].slide == .line(15) && paused.reload == nil)
        precondition(make(2.5, offset: 500).schedule(at: now).frames.first?.slide == .line(0))
        precondition(make(0, offset: -500).schedule(at: now).frames[1].date == now.addingTimeInterval(3.5))
        precondition(make(120).schedule(at: now).frames.first?.slide == .line(39))
        precondition(make(2).samePresentation(as: make(2.1)))
        precondition(!make(2).samePresentation(as: make(2.5)))
        precondition(make(translate: false).cues.allSatisfy { $0.translation == nil })
        lines = [lines[0], lines[0], lines[2]]
        precondition(make().cues.count == 2)
        lines = []
        precondition(make().schedule(at: now).frames.first?.slide == .cover)
        let idle = WidgetPlayback(snapshot: nil, lyrics: nil, totalOffsetMs: 0, showTranslation: false, artwork: art)
        precondition(idle.artwork == nil && idle.schedule(at: now).frames.first?.slide == .idle)
        print("PASS 100 lines, intro, ending, pause, seek, offsets, coalescing, translation, duplicate timestamps, no lyrics and plist roundtrip")
    }
}

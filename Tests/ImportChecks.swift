import Foundation

@main
enum ImportChecks {
    static func track(_ id: String, _ source: MusicSource = .appleMusic,
                      title: String = "Sample") -> PlaybackSnapshot {
        PlaybackSnapshot(trackID: id, title: title, artist: "Example", duration: 60,
                         currentPosition: 3, isPlaying: true, source: source)
    }

    static func main() async throws {
        let song = track("1")
        let sample = "[00:01.00]Test\n[00:01.00]測試\n[00:02.20]<00:02.20>A<00:02.60>B"
        let lines = LyricsParser.parseLRC(sample, defaultDuration: song.duration)
        precondition(lines.count == 2 && lines[0].translatedText == "測試")
        precondition(lines[1].words.count == 2 && lines[1].words[1].startTime == 2.6)
        let ttml = """
        <tt:tt xmlns:tt="http://www.w3.org/ns/ttml"><tt:body><tt:div>
        <tt:p begin="500ms" end="00:00:02.30"><tt:span begin="0.5s" end="1s">A</tt:span></tt:p>
        </tt:div></tt:body></tt:tt>
        """
        let timed = LyricsParser.parseTTML(Data(ttml.utf8))
        precondition(timed.count == 1 && timed[0].startTime == 0.5)
        precondition(timed[0].words.first?.endTime == 1)
        precondition(LyricsParser.parseTTML(Data("<tt><p>untimed</p></tt>".utf8)).isEmpty)
        precondition(song.importKey == track("1").importKey)
        precondition(song.importKey != track("2").importKey)
        precondition(song.importKey != track("1", .spotify).importKey)
        precondition(track("0").importKey != track("0", title: "Sample (Live)").importKey)
        precondition(track("a", .shazam).importKey == track("b", .shazam).importKey)
        precondition(ImportedLyrics.isSavedCopy(song.importKey))
        precondition(!ImportedLyrics.isSavedCopy(TitleNormalizer.canonicalTrackKey(title: "Intro", artist: "Import/Label")))
        print("Parser and saved copy checks passed")
    }
}

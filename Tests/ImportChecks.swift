import Foundation

@main
enum ImportChecks {
    static func track(_ id: String, _ source: MusicSource = .appleMusic,
                      title: String = "Sample") -> PlaybackSnapshot {
        PlaybackSnapshot(trackID: id, title: title, artist: "Example", duration: 60,
                         currentPosition: 3, isPlaying: true, source: source)
    }

    static func reject(_ data: Data, _ ext: String) throws {
        do {
            _ = try ImportedLyrics.parse(data, extension: ext, for: track("1"))
            fatalError("Invalid \(ext) import accepted")
        } catch is ImportedLyrics.Failure {}
    }

    static func main() async throws {
        let song = track("1")
        let sample = "[00:01.00]Test\n[00:01.00]測試\n[00:02.20]<00:02.20>A<00:02.60>B"
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".LRC")
        try Data(sample.utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let doc = try await ImportedLyrics.read(file, for: song)
        precondition(doc.lines.count == 2 && doc.lines[0].translatedText == "測試")
        precondition(doc.lines[1].words.count == 2 && doc.lines[1].words[1].startTime == 2.6)
        let roundTrip = try JSONDecoder().decode(LyricsDocument.self, from: JSONEncoder().encode(doc))
        precondition(roundTrip == doc)
        let wide = try ImportedLyrics.parse(sample.data(using: .utf16)!, extension: "txt", for: song)
        precondition(wide.lines.count == 2)
        let ttml = """
        <tt:tt xmlns:tt="http://www.w3.org/ns/ttml"><tt:body><tt:div>
        <tt:p begin="500ms" end="00:00:02.30"><tt:span begin="0.5s" end="1s">A</tt:span></tt:p>
        </tt:div></tt:body></tt:tt>
        """
        let timed = try ImportedLyrics.parse(Data(ttml.utf8), extension: "ttml", for: song)
        precondition(timed.lines.count == 1 && timed.lines[0].startTime == 0.5)
        precondition(timed.lines[0].words.first?.endTime == 1)
        try reject(Data("no timing".utf8), "lrc")
        try reject(Data("<tt><p>untimed</p></tt>".utf8), "xml")
        try reject(Data("<tt><p begin='0s'>A</p>".utf8), "ttml")
        try reject(Data(sample.utf8), "mp3")
        try reject(Data(repeating: 0, count: ImportedLyrics.limit + 1), "lrc")
        precondition(song.importKey == track("1").importKey)
        precondition(song.importKey != track("2").importKey)
        precondition(song.importKey != track("1", .spotify).importKey)
        precondition(track("0").importKey != track("0", title: "Sample (Live)").importKey)
        precondition(track("a", .shazam).importKey == track("b", .shazam).importKey)
        precondition(ImportedLyrics.isSavedCopy(song.importKey))
        precondition(!ImportedLyrics.isSavedCopy(TitleNormalizer.canonicalTrackKey(title: "Intro", artist: "Import/Label")))
        print("Import checks passed")
    }
}

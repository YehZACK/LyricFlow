// Standalone Swift tests. Fail closed on network use.
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

enum MetadataDownloads {
    static let session = Offline()
    struct Offline {
        func data(for request: URLRequest) async throws -> (Data, URLResponse) {
            fatalError("Unexpected network request")
        }
    }
}

@main enum LyricsRolesAndKeysChecks {
    static func track(_ title: String = "Demo", _ id: String = "0", _ source: MusicSource = .appleMusic,
                      album: String = "First", duration: Double = 180, store: String? = nil) -> PlaybackSnapshot {
        PlaybackSnapshot(trackID: id, storeID: store, title: title, artist: "Test", album: album,
                         duration: duration, currentPosition: 0, isPlaying: false, source: source)
    }

    static func document(_ lines: [LyricLine], id: String = "verified_lrclib_12") -> LyricsDocument {
        LyricsDocument(id: id, trackTitle: "Demo", artist: "Test", duration: 180,
                       sourceName: "Fixture", lines: lines, isSynced: true)
    }

    static func parse(_ body: String) -> [LyricLine] {
        let xml = """
        <tt xmlns:ttm="http://www.w3.org/ns/ttml#metadata"><body><div>
        \(body)
        </div></body></tt>
        """
        return LyricsParser.parseTTML(Data(xml.utf8))
    }

    static func main() throws {
        let lines = parse("""
        <p begin="1s" end="3s" ttm:agent="v1"><span begin="1s" end="2s">A</span><span ttm:role="x-bg"><span begin="1.5s" end="2.5s">B</span></span></p>
        <p ttm:agent="v2"><span begin="3s" end="4s">C</span></p>
        <p begin="4s" end="7s">D<br/>E</p>
        <p begin="7s" end="10s"><span begin="7s" end="10s">F<span begin="8s" end="9s">G</span>H</span></p>
        <p begin="10s" dur="2s" ttm:agent="v1000" xml:space="preserve">  I  <![CDATA[J]]>  K </p>
        <p begin="11s" end="12s" ttm:agent="v2" ttm:role="x-bg">L</p>
        <p begin="NaN"><span begin="bad">invalid</span></p>
        """)
        precondition(lines.map(\.text) == ["A", "C", "D\nE", "FGH", "  I  J  K ", "L"])
        let lead = lines[0], backing = lead.companions![0]
        precondition(lead.voice?.secondary == false && lead.voice?.agent == "v1")
        precondition(lead.words.map(\.text) == ["A"] && lead.comparisonText == "AB")
        precondition(backing.text == "B" && backing.voice?.background == true && backing.voice?.agent == "v1")
        precondition(backing.startTime == 1.5 && backing.endTime == 2.5 && backing.words.count == 1)
        precondition(lines[1].startTime == 3 && lines[1].endTime == 4 && lines[1].voice?.secondary == true)
        precondition(lines[3].words.map(\.startTime) == [7,8,9] && lines[3].words.map(\.endTime) == [8,9,10])
        precondition(lines[4].voice?.secondary == false && lines[4].endTime == 12)
        precondition(lines[5].voice?.secondary == true && lines[5].voice?.background == true)
        let duo = parse("""
        <p><span ttm:agent="a" begin="1s" end="2s">One</span>  <span ttm:agent="a" begin="2s" end="3s">Two</span><span ttm:agent="b" begin="1s" end="3s">Three</span></p>
        """)
        precondition(duo[0].text == "One  Two" && duo[0].companions?.first?.voice?.secondary == true)
        let punctuated = parse(#"<p begin="0s" end="5s">A<span ttm:role="x-bg"> ( <span begin="1s" end="2s">B</span> ) </span></p>"#)
        let harmony = punctuated[0].companions![0]
        precondition(harmony.text == " ( B ) " && harmony.startTime == 1 && harmony.endTime == 2)
        let doc = document(lines)
        let timeline = VocalTimeline(doc)
        precondition(timeline.activeIDs(at: 1) == [lead.id])
        precondition(timeline.activeIDs(at: 2.5) == [lead.id])
        precondition(timeline.activeIDs(at: 1.5) == [lead.id, backing.id])
        precondition(timeline.activeIDs(at: 11) == [lines[4].id, lines[5].id])
        precondition(timeline.activeIDs(at: 12).isEmpty)
        precondition(LyricsParser.parseLRC("[00:01]pre <00:01.5>fix").first?.text == "pre fix")
        print("PASS nested timing, missing begin, spaces, br, CDATA, singer lanes, seek and concurrent vocals")

        let encoded = try JSONEncoder().encode(doc)
        let decoded = try JSONDecoder().decode(LyricsDocument.self, from: encoded)
        precondition(doc == decoded)
        let old = #"{"id":"verified_lrclib_1","trackTitle":"Demo","artist":"Test","duration":180,"sourceName":"Test","lines":[{"id":"AB4DF470-332E-46B7-B31A-C31DB77456DE","startTime":1,"endTime":4,"text":"old","words":[]}],"isSynced":true,"isInstrumental":false}"#
        let legacy = try JSONDecoder().decode(LyricsDocument.self, from: Data(old.utf8))
        precondition(legacy.lines[0].voice == nil && legacy.lines[0].companions == nil)
        let updated = doc.updatingTranslations([lead.id: "甲", backing.id: "乙"])
        precondition(updated.lines[0].companions?[0].translatedText == "乙")
        precondition(updated.updatingTranslations([:], clear: true) == doc)
        var batchRows = [lines[2], backing]
        let batch = LyricTranslator.TranslationBatch(indices: [0,1], rows: batchRows)
        batch.apply([0:"变化",2:"测试"], to: &batchRows)
        precondition(batchRows[0].translatedText == nil && batchRows[1].translatedText == "測試")
        batch.apply([0:"变化",1:"开始"], to: &batchRows)
        precondition(batchRows[0].translatedText == "變化\n開始" && batchRows[1].voice == backing.voice)
        precondition(LyricTranslator.toTraditionalChinese("  变化\n开始 ") == "  變化\n開始 ")
        let zh = document(parse(#"<p begin="1s">中文<span ttm:role="x-bg">背景</span></p>"#))
        let translated = zh.updatingTranslations([zh.lines[0].id:"X", zh.lines[0].companions![0].id:"Y"])
        precondition(translated.originalIfChinese == zh && !LyricTranslator().needsTranslation(translated))
        let split = document(parse(#"<p begin="1s">alpha<span ttm:role="x-bg">beta</span>gamma123456</p>"#), id:"betterlyrics_demo")
        let trusted = document(parse(#"<p begin="1s">alphabetagamma123456</p>"#))
        let wrong = document(parse(#"<p begin="1s">alphagamma123456</p>"#))
        let match = LyricMatch(title:"Demo", artist:"Test", duration:180)
        precondition(match.filter([trusted, split]).count == 2 && match.filter([wrong, split]).count == 1)
        print("PASS legacy and new cache, translation reconstruction, Traditional Chinese and strict full-body validation")

        let titles = ["Demo","Demo (Live)","Demo - Remastered"]
        precondition(Set(titles.map { TitleNormalizer.canonicalTrackKey(title:$0, artist:"Test") }).count == 1)
        let keys = titles.map { track($0).preferenceKey }
        precondition(Set(keys).count == 3)
        let offsets = [keys[0]:300, keys[1]:-200, keys[2]:50]
        let saved = try JSONEncoder().encode(offsets)
        let restored = try JSONDecoder().decode([String:Int].self, from:saved)
        precondition(titles.map { restored[track($0).preferenceKey]! } == [300,-200,50])
        precondition(track(" Demo ", "").preferenceKey == keys[0])
        precondition(track(album:"Other").preferenceKey != keys[0] && track(duration:183).preferenceKey != keys[0])
        precondition(track("Demo","1").preferenceKey == track("Localized","1").preferenceKey)
        precondition(track("Demo","1").preferenceKey != track("Demo","2").preferenceKey)
        precondition(track("Demo","1").preferenceKey != track("Demo","1",.spotify).preferenceKey)
        precondition(track(store:"10").preferenceKey != track(store:"11").preferenceKey)
        precondition(track("Demo",UUID().uuidString,.shazam).preferenceKey == track("Demo",UUID().uuidString,.shazam).preferenceKey)
        precondition(track("Demo","a",.shazam).preferenceKey != track("Demo","b",.shazam).preferenceKey)
        precondition(!ImportedLyrics.isSavedCopy(keys[0]) && ImportedLyrics.isSavedCopy(track().importKey))
        precondition(track().matchesLegacyRecording(legacy) && !track("Demo (Live)").matchesLegacyRecording(legacy))
        precondition(!track(duration: 185).matchesLegacyRecording(legacy))
        print("PASS source/ID, album, duration, release variants, offset restoration, legacy migration guards and import isolation")
    }
}

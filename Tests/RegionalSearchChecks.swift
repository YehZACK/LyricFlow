// Offline only. Compile with LyricsFetcher, RegionalLyrics, LyricTranslator,
// LyricMatch, LyricModels and LyricsParser instead of NetworkTelemetryMonitor.
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

enum MetadataDownloads { static let session = FixtureSession() }
struct FixtureSession {
    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        let url = request.url!
        precondition(request.value(forHTTPHeaderField: "Authorization") == nil)
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems ?? []
        func param(_ name: String) -> String { items.first { $0.name == name }?.value ?? "" }
        let json: String
        switch url.host {
        case "itunes.apple.com":
            if param("country") == "TW" {
                json = #"{"results":[{"trackId":7,"trackName":"範例","artistName":"測試","trackTimeMillis":268000}]}"#
            } else if param("country") == "JP" {
                json = #"{"results":[{"trackId":7,"trackName":"Demo","artistName":"Example","trackTimeMillis":268000}]}"#
            } else {
                json = #"{"results":[{"trackId":8,"trackName":"Wrong","artistName":"Wrong","trackTimeMillis":268000}]}"#
            }
        case "lrclib.net":
            if param("track_name") == "Demo" {
                json = #"[{"id":8,"trackName":"Demo","artistName":"Example","duration":268,"syncedLyrics":"[00:01.00]Fixture for a language test"}]"#
            } else {
                json = #"[{"id":9,"trackName":"I Feel It Coming","artistName":"The Weeknd, Daft Punk","duration":269,"syncedLyrics":"[00:01.00]Fixture for a metadata test"}]"#
            }
        case "c.y.qq.com":
            if url.path.contains("search") {
                json = #"{"data":{"song":{"list":[{"songmid":"k","songname":"I Feel It Coming","singer":[{"name":"The Weeknd"}],"interval":268}]}}}"#
            } else {
                json = #"{"lyric":"[00:01.00]Fixture for a metadata test","trans":"[00:01.00]測試資料"}"#
            }
        case "lyrics.kugou.com":
            if url.path.contains("search") {
                json = #"{"candidates":[{"id":4,"song":"I Feel It Coming","singer":"The Weeknd","duration":268000,"accesskey":"demo"}]}"#
            } else {
                json = #"{"content":"[00:01.00]Fixture for a metadata test"}"#
            }
        case "search.kuwo.cn":
            json = #"{"abslist":[{"MUSICRID":"MUSIC_99","SONGNAME":"I Feel It Coming","ARTIST":"The Weeknd","DURATION":"268"}]}"#
        case "m.kuwo.cn":
            json = #"{"data":{"lrclist":[{"time":"1","lineLyric":"Fixture for a metadata test"}]}}"#
        case "beautiful-lyrics.socalifornian.live":
            json = #"{"Type":"Syllable","Content":[{"Type":"Vocal","Lead":{"StartTime":1,"EndTime":3,"Syllables":[{"Text":"Fixture for a metadata test","StartTime":1,"EndTime":3}]}}]}"#
        default: throw URLError(.cannotConnectToHost)
        }
        return (Data(json.utf8),HTTPURLResponse(url:url,statusCode:200,httpVersion:nil,headerFields:nil)!)
    }
}

@main struct SearchChecks {
    static func main() async {
        let f = LyricsFetcher()
        let title = "I Feel It Coming (feat. Daft Punk)"
        let check = LyricMatch(title: title, artist: "The Weeknd", duration: 268)
        precondition(!check.accepts("I Feel It Coming (ft. Another)", "The Weeknd", 268))
        precondition(!check.accepts("I Feel It Coming (Remix)", "The Weeknd", 268))
        let list = await f.searchCandidates(title: title, artist: "The Weeknd", duration: 268)
        precondition(list.count == 4 && list.first?.id == "verified_qq_k" && list.last?.duration == 269)
        let spotify = await f.searchCandidates(title: title, artist: "The Weeknd", duration: 268, spotifyID: String(repeating:"a",count:22))
        precondition(spotify.count == 5 && spotify.first?.lines.first?.words.count == 1)
        precondition(spotify.first?.lines.first?.translatedText == "測試資料")
        let alt = await f.searchCandidates(title: "範例", artist: "測試", duration: 268)
        precondition(alt.count == 1 && alt.first?.id == "verified_catalog_7_verified_lrclib_8")
        let missing = await f.searchCandidates(title:"Unknown", artist:"Unrelated", duration:268)
        precondition(missing.isEmpty)
        print("PASS guests, variants, 4 providers, Spotify without credentials, timing, bilingual ranking, catalog aliases, misses")
    }
}

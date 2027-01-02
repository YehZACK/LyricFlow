// Metadata only. Every response and timing marker is synthetic. No live client.
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

enum MetadataDownloads {
    static let session = Fixtures()
    struct Fixtures {
        func data(for request: URLRequest) async throws -> (Data, URLResponse) {
            guard let url = request.url else { throw URLError(.badURL) }
            let result: Any
            switch url.host {
            case "lrclib.net":
                let sample = "[00:10.50]marker01\n[01:00.50]marker02\n[03:30.50]marker03\n[offset:+500]"
                func row(_ id: Int, _ album: String, _ duration: Double, title: String = "Sweater Weather") -> [String: Any] {
                    ["id":id, "trackName":title, "artistName":"The Neighbourhood", "albumName":album,
                     "duration":duration, "syncedLyrics":sample]
                }
                result = [row(1, "Sweater Weather - Single", 240), row(2, "I Love You.", 240.35),
                          row(3, "Radio Edit", 240), row(4, "I Love You.", 240, title:"Sweater Weather (Live)"),
                          row(5, "I Love You.", 245), row(6, "I Love You.", 240, title:"Sweater Weather (Slowed)")]
            case "lyrics-api.boidu.dev":
                // Same complete body, wrong clock. This used to win on word timing.
                let xml = "<tt><body><div>" + [14,64,214].enumerated().map { i,t in
                    "<p begin=\"\(t)s\"><span begin=\"\(t)s\" end=\"\(t+1)s\">marker0\(i+1)</span></p>"
                }.joined() + "</div></body></tt>"
                result = ["ttml":xml]
            default: throw URLError(.cannotConnectToHost)
            }
            return (try JSONSerialization.data(withJSONObject: result),
                    HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
    }
}

@main enum SweaterWeatherChecks {
    static func main() async throws {
        let name = "Sweater Weather", artist = "The Neighbourhood", album = "I Love You."
        let f = LyricsFetcher()
        let songs = await f.searchCandidates(title: name, artist: artist, album: album, duration: 240)
        precondition(songs.map(\.id) == ["verified_lrclib_2"])
        let studio = songs[0]
        let match = LyricMatch(title: name, artist: artist, duration: 240, album: album)
        precondition(match.usableCache(studio))
        var old = studio
        old.timingRevision = nil
        precondition(!match.usableCache(old))
        old.timingRevision = LyricMatch.revision
        old.releaseAlbum = "Sweater Weather - Radio Edit"
        precondition(!match.usableCache(old))
        precondition(match.accepts(name, artist, 242) && !match.accepts(name, artist, 242.01))
        precondition(!match.accepts(name, "Different artist", 240))
        for version in ["Radio Edit", "Single", "Slowed + Reverb", "Live", "Demo"] {
            precondition(!match.accepts(name + " (\(version))", artist, 240))
        }
        let single = await f.searchCandidates(title:name, artist:artist, album:"Sweater Weather - Single", duration:240)
        precondition(single.map(\.id) == ["verified_lrclib_1"])
        func copy(_ id: String, _ shift: Double) -> LyricsDocument {
            let lines = studio.lines.map { LyricLine(startTime: $0.startTime + shift,
                endTime: $0.endTime + shift, text: $0.text) }
            return LyricsDocument(id:id, trackTitle:name, artist:artist,duration:240,
                                  releaseAlbum:album,sourceName:"fixture", lines: lines, isSynced:true)
        }
        let second = copy("verified_qq_42", 0.12)
        let outlier = copy("verified_kugou_9", 3)
        precondition(LyricsFetcher.ranked([outlier, studio, second], duration:240, album:album).first?.id != outlier.id)
        let good = copy("betterlyrics_good", 0.1), wrong = copy("betterlyrics_wrong", 4)
        precondition(match.filter([studio, good, wrong]) == [studio,good])
        var bad = second
        bad.lines.reverse()
        precondition(!match.verified(bad))
        print("PASS Sweater Weather album, single, radio/live/slowed, duration, provider consensus, shifted TTML and stale cache")
        precondition(studio.lines.map(\.startTime) == [10,60,210])
        let at = Date(timeIntervalSinceReferenceDate: 0)
        let song = PlaybackSnapshot(trackID:"a", title:name, artist:artist, album:album, duration:240,
            currentPosition:0, isPlaying:true, source:.appleMusic, referenceDate:at)
        let clock = SyncClockEngine()
        for (i, start) in [10.0,60.0,210.0].enumerated() {
            let before = clock.activeLineIndex(in:studio, snapshot:song, at:at.addingTimeInterval(start - 0.001))
            precondition(before == (i == 0 ? nil : i-1))
            precondition(clock.activeLineIndex(in:studio, snapshot:song, at:at.addingTimeInterval(start)) == i)
            precondition(clock.activeLineIndex(in:studio,snapshot:song,trackOffsetMs:200, routeOffsetMs:-100,
                                               at:at.addingTimeInterval(start-0.099)) == i)
        }
        let repeated = LyricsParser.parseLRC("[offset:-250]\n[00:10][01:10]<00:10.00>A<00:10.25>B<00:11.10>")
        precondition(repeated.map(\.startTime) == [10.25,70.25])
        precondition(repeated[1].words.map(\.startTime) == [70.25,70.5])
        precondition(abs(repeated[1].words.last!.endTime - 71.35) < 0.001)
        let timed = LyricsParser.parseTTML(Data("""
        <tt xmlns:ttp="http://www.w3.org/ns/ttml#parameter" ttp:frameRate="25" ttp:tickRate="100">
        <body><div><p begin="00:00:10:05" end="12s">T</p><p><span begin="1300t" dur="10f">F</span></p>
        <p begin="0.5m" end="31000ms">M</p></div></body></tt>
        """.utf8))
        precondition(timed.map(\.startTime) == [10.2,13,30] && timed[1].endTime == 13.4)
        let relative = LyricsParser.parseTTML(Data("""
        <tt><body><div begin="10s"><p begin="2s" end="5s"><span begin="0.5s" end="1s">A</span></p></div></body></tt>
        """.utf8))
        precondition(relative[0].startTime == 12 && relative[0].words[0].startTime == 12.5 && relative[0].words[0].endTime == 13)
        let timeline = VocalTimeline(studio)
        precondition(timeline.nextWake(after:9.5) == 0.5 && timeline.nextWake(after:210) == nil)
        print("PASS signed offset, repeated enhanced LRC, TTML frames/ticks/clock, playback and route boundaries")
    }
}

import Foundation

@main
enum PlaybackPresentationChecks {
    static func main() {
        let artistID = "Abcd1234567890Abcd1234"
        let apple = URL(string: "https://music.apple.com/tw/artist/sample/12")!
        let wiki = URL(string: "https://zh.wikipedia.org/wiki/Example")!
        let artist = SpotifyArtist(id: artistID, name: "Artist & Band")
        for mode in [MusicSource.spotify, .appleMusic, .spotify, .shazam] {
            let page = ArtistPage(source: mode, spotify: artist, name: "Artist & Band, Guest",
                                  apple: apple, wiki: wiki)!
            if mode == .spotify {
                precondition(page.appURL?.absoluteString == "spotify:artist:" + artistID)
                precondition(page.webURL.absoluteString == "https://open.spotify.com/artist/" + artistID)
            } else {
                precondition(page.webURL == apple && page.appURL == nil)
            }
        }
        let empty = ArtistPage(source: .spotify, spotify: artist, name: "Artist", apple: nil, wiki: nil)
        precondition(empty?.webURL == artist.profileURL)
        let query = "團名 A/B & C?#%"
        for invalid in [nil, "bad", "../wrong", String(repeating: "x", count: 21) + "/"] as [String?] {
            let page = ArtistPage(source: .spotify, spotify: SpotifyArtist(id: invalid, name: query),
                                  name: "group, guest", apple: apple, wiki: wiki)!
            precondition(page.appURL == nil && page.webURL.host == "open.spotify.com")
            let parts = URLComponents(url: page.webURL, resolvingAgainstBaseURL: false)!
            let path = parts.percentEncodedPath.split(separator: "/")
            precondition(path.count == 3 && path[1].removingPercentEncoding == query)
            precondition(parts.query == nil && parts.fragment == nil)
        }
        let search = ArtistPage(source: .spotify, spotify: nil, name: "keshi", apple: apple, wiki: wiki)
        precondition(search?.webURL.absoluteString == "https://open.spotify.com/search/keshi/artists")
        precondition(ArtistPage(source: .spotify, spotify: nil, name: "  ", apple: apple, wiki: wiki) == nil)
        precondition(ArtistPage(source: .appleMusic, spotify: nil, name: "", apple: nil, wiki: wiki)?.webURL == wiki)
        print("PASS Spotify artist URI, web fallback, missing IDs, multiple artists and source switches")

        let mode = AudioFormatInfo.appleMusic(localFile: false)
        precondition(mode.label == "Apple Music 串流模式" && mode.fullLabel == mode.label)
        let detail = AudioFormatInfo.appleMusic(localFile: false, catalogFormat: "無損")
        precondition(detail.label == mode.label && detail.fullLabel == mode.label + " · 目錄支援 · 無損")
        let local = AudioFormatInfo.appleMusic(localFile: true, catalogFormat: "無損")
        precondition(local.fullLabel == "Apple Music 本機音訊")
        let spotify = AudioFormatInfo(label: "Spotify 串流音訊")
        precondition(spotify.fullLabel == "Spotify 串流音訊")
        print("PASS Apple Music badge with and without catalog metadata, local audio and Spotify")
    }
}

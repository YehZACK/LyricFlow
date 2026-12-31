import Foundation

@main
enum SpotifyPlaybackChecks {
    static func main() {
        for (seconds, expected) in [(-0.1, 0), (0, 0), (9.612, 9612), (180, 179999), (220, 179999)] {
            let url = SpotifyPlaybackPolicy.seekURL(seconds: seconds, duration: 180)!
            precondition(SpotifyPlaybackPolicy.allows(url))
            precondition(url.absoluteString == "https://api.spotify.com/v1/me/player/seek?position_ms=\(expected)")
        }
        for value: Double in [.infinity, -.infinity, .nan] {
            precondition(SpotifyPlaybackPolicy.seekURL(seconds: value, duration: 180) == nil)
            precondition(SpotifyPlaybackPolicy.seekURL(seconds: 1, duration: value) == nil)
        }
        precondition(SpotifyPlaybackPolicy.seekURL(seconds: 5, duration: 0) == nil)
        precondition(SpotifyPlaybackPolicy.allows(URL(string: "https://accounts.spotify.com/api/token")!))
        for value in ["http://api.spotify.com/v1/me/player", "https://api.spotify.com.example.org/v1/me/player",
                      "https://accounts.spotify.com/unrelated", "https://api.spotify.com:8443/v1/me/player",
                      "https://example.org/lyrics", "https://api.spotify.com@other.example.org/v1/me/player"] {
            precondition(!SpotifyPlaybackPolicy.allows(URL(string: value)!))
        }
        print("Spotify playback policy checks passed")
    }
}

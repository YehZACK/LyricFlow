import Foundation

enum SpotifyPlaybackPolicy {
    static func seekURL(seconds: Double, duration: Double) -> URL? {
        guard seconds.isFinite, duration.isFinite, duration > 0, duration < 1e10 else { return nil }
        let ms = max(0, min((seconds * 1000).rounded(), (duration * 1000).rounded(.down) - 1))
        return URL(string: "https://api.spotify.com/v1/me/player/seek?position_ms=\(Int(ms))")
    }

    static func allows(_ url: URL) -> Bool {
        guard url.scheme == "https", url.user == nil, url.password == nil,
              url.port == nil || url.port == 443 else { return false }
        switch url.host {
        case "accounts.spotify.com": return url.path == "/api/token"
        case "api.spotify.com": return url.path.hasPrefix("/v1/me/")
        default: return false
        }
    }
}

import AuthenticationServices
import CryptoKit
import Foundation

/// Spotify Web API monitor with OAuth 2.0 PKCE, refresh_token auto-renewal,
/// RTT latency compensation, playback controls, and 429 rate-limit backoff.
@MainActor
public final class SpotifyMonitor: NSObject, ASWebAuthenticationPresentationContextProviding {
    public var clientID: String = UserDefaults.standard.string(forKey: "lf_spotifyClientID") ?? "" {
        didSet {
            UserDefaults.standard.set(clientID.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "lf_spotifyClientID")
        }
    }
    public let redirectURI: String = "lyricflow://spotify-callback"
    public var onSnapshot: ((PlaybackSnapshot?) -> Void)?
    public var onStatusChange: ((String) -> Void)?
    public var onPlaybackModesChanged: ((Bool, PlaybackRepeatMode) -> Void)?

    private var accessToken: String? = UserDefaults.standard.string(forKey: "lf_spotifyAccessToken") {
        didSet {
            UserDefaults.standard.set(accessToken, forKey: "lf_spotifyAccessToken")
        }
    }
    private var refreshToken: String? = UserDefaults.standard.string(forKey: "lf_spotifyRefreshToken") {
        didSet {
            UserDefaults.standard.set(refreshToken, forKey: "lf_spotifyRefreshToken")
        }
    }
    private var pollingTask: Task<Void, Never>?
    private var codeVerifier: String = ""

    public var isConnected: Bool {
        guard let token = accessToken else { return false }
        return !token.isEmpty
    }

    public var currentAccessToken: String? { accessToken }

    public var hasValidClientID: Bool {
        let trimmed = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && trimmed != "YOUR_SPOTIFY_CLIENT_ID"
    }

    public func disconnect() {
        stopPolling()
        accessToken = nil
        refreshToken = nil
        onSnapshot?(nil)
    }

    public func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow) ?? ASPresentationAnchor()
    }

    public func authorize() async throws {
        let trimmedID = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedID.isEmpty && trimmedID != "YOUR_SPOTIFY_CLIENT_ID" else {
            throw URLError(.userAuthenticationRequired)
        }
        clientID = trimmedID
        codeVerifier = Self.generateCodeVerifier()
        let challenge = Self.codeChallenge(for: codeVerifier)

        var components = URLComponents(string: "https://accounts.spotify.com/authorize")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "scope", value: "user-read-currently-playing user-read-playback-state user-modify-playback-state user-library-read user-library-modify")
        ]

        let callbackURL: URL = try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(
                url: components.url!,
                callbackURLScheme: "lyricflow"
            ) { url, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let url {
                    continuation.resume(returning: url)
                }
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = false
            session.start()
        }

        guard let code = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false)?
            .queryItems?.first(where: { $0.name == "code" })?.value else {
            throw URLError(.userAuthenticationRequired)
        }

        try await exchangeCodeForToken(code: code)
    }

    private func exchangeCodeForToken(code: String) async throws {
        var req = URLRequest(url: URL(string: "https://accounts.spotify.com/api/token")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        let bodyParams = [
            "client_id": clientID,
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": redirectURI,
            "code_verifier": codeVerifier
        ]
        req.httpBody = Self.formEncode(bodyParams)

        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.userAuthenticationRequired)
        }
        let decoded = try JSONDecoder().decode(SpotifyTokenResponse.self, from: data)
        accessToken = decoded.access_token
        if let r = decoded.refresh_token, !r.isEmpty {
            refreshToken = r
        }
    }

    private func refreshAccessToken() async -> Bool {
        guard let rToken = refreshToken, !rToken.isEmpty, hasValidClientID else {
            return false
        }
        var req = URLRequest(url: URL(string: "https://accounts.spotify.com/api/token")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = Self.formEncode([
            "client_id": clientID.trimmingCharacters(in: .whitespacesAndNewlines),
            "grant_type": "refresh_token",
            "refresh_token": rToken
        ])

        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                return false
            }
            let decoded = try JSONDecoder().decode(SpotifyTokenResponse.self, from: data)
            accessToken = decoded.access_token
            if let newRefresh = decoded.refresh_token, !newRefresh.isEmpty {
                refreshToken = newRefresh
            }
            return true
        } catch {
            return false
        }
    }

    public func startPolling() {
        stopPolling()
        pollingTask = Task { [weak self] in
            var delaySeconds: UInt64 = 3
            while !Task.isCancelled {
                guard let self else { break }
                delaySeconds = await self.fetchCurrentlyPlaying(allowRefreshRetry: true)
                try? await Task.sleep(nanoseconds: delaySeconds * 1_000_000_000)
            }
        }
    }

    public func stopPolling() {
        pollingTask?.cancel()
        pollingTask = nil
    }

    /// Fetches Spotify playback state (with automatic 401 refresh_token renewal),
    /// measures RTT to compensate network lag, and adapts polling interval.
    private func fetchCurrentlyPlaying(allowRefreshRetry: Bool) async -> UInt64 {
        guard let token = accessToken, !token.isEmpty else {
            onStatusChange?("請先到設定登入 Spotify 帳號")
            return 10
        }

        // /v1/me/player returns shuffle_state & repeat_state in addition to track info
        var req = URLRequest(url: URL(string: "https://api.spotify.com/v1/me/player")!)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let t0 = Date()
        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            let rtt = Date().timeIntervalSince(t0)

            guard let http = response as? HTTPURLResponse else { return 6 }
            if http.statusCode == 401 {
                if allowRefreshRetry, await refreshAccessToken() {
                    return await fetchCurrentlyPlaying(allowRefreshRetry: false)
                }
                accessToken = nil
                onSnapshot?(nil)
                onStatusChange?("Spotify 授權已過期，請到設定重新登入")
                return 15
            }
            if http.statusCode == 403 {
                onStatusChange?("Spotify 權限不足，請確認開發者白名單與重新授權")
                return 15
            }
            if http.statusCode == 429 {
                let retryAfter = UInt64(http.value(forHTTPHeaderField: "Retry-After") ?? "10") ?? 10
                return max(retryAfter, 5)
            }
            if http.statusCode == 204 {
                onSnapshot?(nil)
                return 5
            }
            guard http.statusCode == 200 else { return 8 }

            let payload = try JSONDecoder().decode(SpotifyPlayerState.self, from: data)
            if let shuffle = payload.shuffle_state {
                let rep: PlaybackRepeatMode = {
                    switch payload.repeat_state {
                    case "track": return .one
                    case "context": return .all
                    default: return .off
                    }
                }()
                onPlaybackModesChanged?(shuffle, rep)
            }

            guard let item = payload.item else {
                onSnapshot?(nil)
                return 6
            }

            let position = Double(payload.progress_ms ?? 0) / 1000.0
            let duration = Double(item.duration_ms) / 1000.0
            let snapshot = PlaybackSnapshot(
                trackID: item.id,
                title: item.name,
                artist: item.artists.map(\.name).joined(separator: ", "),
                album: item.album.name,
                duration: duration,
                currentPosition: position,
                networkRTT: rtt,
                isPlaying: payload.is_playing,
                source: .spotify,
                artworkURLString: item.album.images.first?.url
            )
            onSnapshot?(snapshot)

            let remaining = max(2, duration - position)
            if payload.is_playing && remaining < 8 {
                return UInt64(ceil(remaining))
            }
            return payload.is_playing ? 4 : 10
        } catch {
            return 8
        }
    }

    // MARK: - Spotify Playback Controls (Requires Spotify Premium & user-modify-playback-state)
    public func togglePlayPause(currentlyPlaying: Bool) {
        let endpoint = currentlyPlaying ? "https://api.spotify.com/v1/me/player/pause" : "https://api.spotify.com/v1/me/player/play"
        Task {
            _ = await sendPlayerCommand(urlString: endpoint, method: "PUT")
            try? await Task.sleep(nanoseconds: 350_000_000)
            _ = await fetchCurrentlyPlaying(allowRefreshRetry: true)
        }
    }

    public func nextTrack() {
        Task {
            _ = await sendPlayerCommand(urlString: "https://api.spotify.com/v1/me/player/next", method: "POST")
            try? await Task.sleep(nanoseconds: 450_000_000)
            _ = await fetchCurrentlyPlaying(allowRefreshRetry: true)
        }
    }

    public func previousTrack() {
        Task {
            _ = await sendPlayerCommand(urlString: "https://api.spotify.com/v1/me/player/previous", method: "POST")
            try? await Task.sleep(nanoseconds: 450_000_000)
            _ = await fetchCurrentlyPlaying(allowRefreshRetry: true)
        }
    }

    public func setShuffle(_ enabled: Bool) {
        Task {
            _ = await sendPlayerCommand(urlString: "https://api.spotify.com/v1/me/player/shuffle?state=\(enabled ? "true" : "false")", method: "PUT")
            try? await Task.sleep(nanoseconds: 300_000_000)
            _ = await fetchCurrentlyPlaying(allowRefreshRetry: true)
        }
    }

    public func setRepeat(_ mode: PlaybackRepeatMode) {
        let state: String = {
            switch mode {
            case .off: return "off"
            case .all: return "context"
            case .one: return "track"
            }
        }()
        Task {
            _ = await sendPlayerCommand(urlString: "https://api.spotify.com/v1/me/player/repeat?state=\(state)", method: "PUT")
            try? await Task.sleep(nanoseconds: 300_000_000)
            _ = await fetchCurrentlyPlaying(allowRefreshRetry: true)
        }
    }

    private func sendPlayerCommand(urlString: String, method: String, allowRetry: Bool = true) async -> Bool {
        guard let token = accessToken, !token.isEmpty, let url = URL(string: urlString) else { return false }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        do {
            let (_, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse else { return false }
            if http.statusCode == 401, allowRetry, await refreshAccessToken() {
                return await sendPlayerCommand(urlString: urlString, method: method, allowRetry: false)
            }
            return (200...299).contains(http.statusCode)
        } catch {
            return false
        }
    }

    public func checkIsTrackLiked(trackID: String) async -> Bool? {
        guard let token = accessToken else { return nil }
        guard let url = URL(string: "https://api.spotify.com/v1/me/tracks/contains?ids=\(trackID)") else { return nil }
        var req = URLRequest(url: url)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let arr = try? JSONDecoder().decode([Bool].self, from: data) else { return nil }
        return arr.first
    }

    public func setTrackLiked(trackID: String, liked: Bool) async -> Bool {
        guard let token = accessToken else { return false }
        guard let url = URL(string: "https://api.spotify.com/v1/me/tracks?ids=\(trackID)") else { return false }
        var req = URLRequest(url: url)
        req.httpMethod = liked ? "PUT" : "DELETE"
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        guard let (_, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse else { return false }
        return (200...299).contains(http.statusCode)
    }

    private static func formEncode(_ params: [String: String]) -> Data? {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&+=?")
        return params
            .map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")" }
            .joined(separator: "&")
            .data(using: .utf8)
    }

    private static func generateCodeVerifier() -> String {
        let bytes = (0..<32).map { _ in UInt8.random(in: 0...255) }
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func codeChallenge(for verifier: String) -> String {
        let digest = SHA256.hash(data: Data(verifier.utf8))
        return Data(digest).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

private struct SpotifyTokenResponse: Decodable {
    let access_token: String
    let refresh_token: String?
}

private struct SpotifyPlayerState: Decodable {
    let is_playing: Bool
    let progress_ms: Int?
    let shuffle_state: Bool?
    let repeat_state: String?
    let item: SpotifyTrack?
}

private struct SpotifyTrack: Decodable {
    let id: String
    let name: String
    let duration_ms: Int
    let artists: [SpotifyArtist]
    let album: SpotifyAlbum
}

private struct SpotifyArtist: Decodable { let name: String }
private struct SpotifyAlbum: Decodable {
    let name: String
    let images: [SpotifyImage]
}
private struct SpotifyImage: Decodable { let url: String }

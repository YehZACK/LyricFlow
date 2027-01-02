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

    public var onControlError: ((String) -> Void)?
    public var onSeekError: ((String) -> Void)?
    private var credentials = SpotifyCredentials.load()
    private var accessToken: String? { credentials?.clientID == clientID ? credentials?.access : nil }
    private var refreshToken: String? { credentials?.clientID == clientID ? credentials?.refresh : nil }
    private var generation = UUID()
    private var seekTask: Task<Void, Never>?
    private var playingID: String?
    private var artworkPrefetch: Task<Void, Never>?
    private var currentArtist: SpotifyArtist?

    func primaryArtist(for trackID: String) -> SpotifyArtist? {
        guard !trackID.isEmpty, trackID == playingID else { return nil }
        return currentArtist
    }

    func profileLink(for name: String, trackID: String?) -> URL? {
        guard let trackID, let artist = primaryArtist(for: trackID),
              artist.name.caseInsensitiveCompare(name) == .orderedSame else { return nil }
        return artist.profileURL
    }
    private var readID = UUID()
    private let session = URLSession(configuration: .ephemeral, delegate: SpotifyRedirectPolicy(), delegateQueue: nil)

    private func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        guard let url = request.url, SpotifyPlaybackPolicy.allows(url) else { throw URLError(.badURL) }
        let original = generation
        try Task.checkCancellation()
        let result = try await session.data(for: request)
        try Task.checkCancellation()
        guard original == generation else { throw CancellationError() }
        return result
    }

    private var pollingTask: Task<Void, Never>?
    private var codeVerifier: String = ""

    public var isConnected: Bool {
        guard let token = accessToken else { return false }
        return !token.isEmpty
    }

    public var hasValidClientID: Bool {
        let trimmed = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && trimmed != "YOUR_SPOTIFY_CLIENT_ID"
    }

    public func disconnect() {
        stopPolling()
        generation = UUID()
        credentials = nil
        SpotifyCredentials.clear()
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
        generation = UUID()
        let attempt = generation
        let state = UUID().uuidString
        codeVerifier = Self.generateCodeVerifier()
        let challenge = Self.codeChallenge(for: codeVerifier)

        var components = URLComponents(string: "https://accounts.spotify.com/authorize")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "state", value: state),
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

        guard attempt == generation, clientID == trimmedID,
              callbackURL.scheme == "lyricflow", callbackURL.host == "spotify-callback",
              let items = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false)?.queryItems,
              items.first(where: { $0.name == "state" })?.value == state,
              let code = items.first(where: { $0.name == "code" })?.value else {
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

        let (data, resp) = try await send(req)
        guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.userAuthenticationRequired)
        }
        let decoded = try JSONDecoder().decode(SpotifyTokenResponse.self, from: data)
        guard let id = bodyParams["client_id"], id == clientID, !decoded.access_token.isEmpty else {
            throw URLError(.userAuthenticationRequired)
        }
        let pair = SpotifyCredentials(access: decoded.access_token, refresh: decoded.refresh_token, clientID: id)
        try pair.save()
        generation = UUID()
        credentials = pair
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
            let (data, resp) = try await send(req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                return false
            }
            let decoded = try JSONDecoder().decode(SpotifyTokenResponse.self, from: data)
            guard refreshToken == rToken, !decoded.access_token.isEmpty else { return false }
            let rotated = decoded.refresh_token.flatMap { $0.isEmpty ? nil : $0 } ?? rToken
            let pair = SpotifyCredentials(access: decoded.access_token, refresh: rotated, clientID: clientID)
            try pair.save()
            credentials = pair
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
        artworkPrefetch?.cancel()
        seekTask?.cancel()
        seekTask = nil
        readID = UUID()
        playingID = nil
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

        let ticket = UUID()
        readID = ticket
        let t0 = Date()
        do {
            let (data, response) = try await send(req)
            guard ticket == readID, token == accessToken else { return 2 }
            let rtt = Date().timeIntervalSince(t0)

            guard let http = response as? HTTPURLResponse else { return 6 }
            if http.statusCode == 401 {
                if allowRefreshRetry, await refreshAccessToken() {
                    return await fetchCurrentlyPlaying(allowRefreshRetry: false)
                }
                guard !Task.isCancelled, token == accessToken, ticket == readID else { return 2 }
                disconnect()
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
                playingID = nil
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
                playingID = nil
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
            if item.id != playingID || payload.shuffle_state != false || payload.repeat_state == "track" {
                artworkPrefetch?.cancel()
                if payload.is_playing, payload.shuffle_state == false, payload.repeat_state != "track" {
                    prepareNextArtwork(currentID: item.id)
                }
            }
            currentArtist = item.artists.first
            playingID = item.id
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

    // Use only the confirmed first queue entry. Never infer it from the
    // album order or forward credentials to a CDN.
    private func prepareNextArtwork(currentID: String) {
        struct Queue: Decodable {
            struct Item: Decodable {
                let id: String?
                let album: SpotifyAlbum?
            }
            let currently_playing: Item?
            let queue: [Item]
        }
        artworkPrefetch = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            guard let self, self.playingID == currentID, let token = self.accessToken,
                  !ProcessInfo.processInfo.isLowPowerModeEnabled,
                  let url = URL(string: "https://api.spotify.com/v1/me/player/queue") else { return }
            var request = URLRequest(url: url, timeoutInterval: 4)
            request.allowsConstrainedNetworkAccess = false
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            guard let (bytes, response) = try? await self.send(request),
                  (response as? HTTPURLResponse)?.statusCode == 200, !Task.isCancelled,
                  let result = try? JSONDecoder().decode(Queue.self, from: bytes),
                  self.playingID == currentID, result.currently_playing?.id == currentID,
                  let first = result.queue.first, let id = first.id, id != currentID,
                  let value = first.album?.images.first?.url, let image = URL(string: value),
                  image.host == "i.scdn.co" else { return }
            _ = await PlayerArtwork.shared.load(image, speculative: true)
        }
    }

    // MARK: - Spotify Playback Controls (Requires Spotify Premium & user-modify-playback-state)
    public func seek(to seconds: TimeInterval, duration: TimeInterval, trackID: String) {
        seekTask?.cancel()
        guard playingID == trackID, let url = SpotifyPlaybackPolicy.seekURL(seconds: seconds, duration: duration) else {
            onSeekError?("播放歌曲或時長尚未確認，請稍後再試。")
            return
        }
        seekTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 120_000_000)
            guard let self, !Task.isCancelled, self.playingID == trackID else { return }
            let ok = await self.sendPlayerCommand(urlString: url.absoluteString, method: "PUT")
            guard !Task.isCancelled, self.playingID == trackID else { return }
            if !ok {
                self.onSeekError?("Spotify 無法跳轉。請確認 Premium、播放裝置、網路及播放控制授權。")
                return
            }
            self.readID = UUID()
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled else { return }
            _ = await self.fetchCurrentlyPlaying(allowRefreshRetry: true)
        }
    }

    private func control(_ path: String, method: String) {
        let sessionID = generation
        Task { [weak self] in
            guard let self, self.generation == sessionID else { return }
            let ok = await self.sendPlayerCommand(urlString: "https://api.spotify.com/v1/me/player/" + path, method: method)
            guard self.generation == sessionID else { return }
            if !ok {
                self.onControlError?("Spotify 未接受操作。請確認 Premium、播放裝置、網路及播放控制授權。")
            }
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard self.generation == sessionID, self.pollingTask != nil else { return }
            _ = await self.fetchCurrentlyPlaying(allowRefreshRetry: true)
        }
    }

    public func togglePlayPause(currentlyPlaying: Bool) {
        control(currentlyPlaying ? "pause" : "play", method: "PUT")
    }

    public func nextTrack() { control("next", method: "POST") }
    public func previousTrack() { control("previous", method: "POST") }

    public func setShuffle(_ enabled: Bool) {
        control("shuffle?state=\(enabled)", method: "PUT")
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
            let (_, resp) = try await send(req)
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
        guard let (data, resp) = try? await send(req),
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
        guard let (_, resp) = try? await send(req),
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

private struct SpotifyAlbum: Decodable {
    let name: String
    let images: [SpotifyImage]
}
private struct SpotifyImage: Decodable { let url: String }

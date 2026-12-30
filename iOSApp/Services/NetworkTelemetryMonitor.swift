import Foundation
import Network
import SwiftUI

/// Tracks live network connection type, lyric-API latency (ms), and App session lyric/metadata bytes.
/// Note: iOS does not expose Apple Music / Spotify audio streaming byte counts to third-party apps.
@MainActor
@Observable
public final class NetworkTelemetryMonitor {
    public static let shared = NetworkTelemetryMonitor()

    public enum ConnectionKind: String, Sendable {
        case wifi = "Wi-Fi"
        case cellular = "行動網路"
        case wired = "有線"
        case offline = "離線"
        case unknown = "連線中"

        public var iconName: String {
            switch self {
            case .wifi: return "wifi"
            case .cellular: return "antenna.radiowaves.left.and.right"
            case .wired: return "cable.connector"
            case .offline: return "wifi.slash"
            case .unknown: return "network"
            }
        }
    }

    public var connectionKind: ConnectionKind = .unknown
    public var latencyMs: Int?
    public var sessionBytes: Int64 = 0
    public var isMeasuring: Bool = false

    private let pathMonitor = NWPathMonitor()
    private let monitorQueue = DispatchQueue(label: "com.yehzack.lyricsflowz.network-telemetry")
    private var started = false
    private var periodicPingTask: Task<Void, Never>?

    private init() {}

    public func start() {
        guard !started else { return }
        started = true

        pathMonitor.pathUpdateHandler = { [weak self] path in
            let kind: ConnectionKind
            if path.status != .satisfied {
                kind = .offline
            } else if path.usesInterfaceType(.wifi) {
                kind = .wifi
            } else if path.usesInterfaceType(.cellular) {
                kind = .cellular
            } else if path.usesInterfaceType(.wiredEthernet) {
                kind = .wired
            } else {
                kind = .unknown
            }
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.connectionKind = kind
                if kind == .offline {
                    self.latencyMs = nil
                } else {
                    self.measureLatency()
                }
            }
        }
        pathMonitor.start(queue: monitorQueue)

        periodicPingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 25_000_000_000)
                guard !Task.isCancelled else { break }
                await MainActor.run {
                    self?.measureLatency()
                }
            }
        }
    }

    public func stop() {
        periodicPingTask?.cancel()
        periodicPingTask = nil
        pathMonitor.cancel()
        started = false
    }

    /// Records bytes transferred by LyricsFlowZ's own API/lyric requests.
    nonisolated public static func recordBytes(_ count: Int) {
        guard count > 0 else { return }
        Task { @MainActor in
            NetworkTelemetryMonitor.shared.sessionBytes += Int64(count)
        }
    }

    /// Measures round-trip latency (ms) to the primary lyric API endpoint.
    public func measureLatency() {
        guard connectionKind != .offline, !isMeasuring else { return }
        isMeasuring = true
        guard let url = URL(string: "https://lrclib.net/api/get?artist_name=test&track_name=test") else {
            isMeasuring = false
            return
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 4.0)
        request.httpMethod = "HEAD"
        let start = CFAbsoluteTimeGetCurrent()

        Task.detached(priority: .utility) {
            let elapsedMs: Int?
            do {
                let (_, response) = try await URLSession.shared.data(for: request)
                let end = CFAbsoluteTimeGetCurrent()
                if (response as? HTTPURLResponse) != nil {
                    elapsedMs = max(1, Int(((end - start) * 1000).rounded()))
                } else {
                    elapsedMs = nil
                }
            } catch {
                elapsedMs = nil
            }
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.latencyMs = elapsedMs
                self.isMeasuring = false
            }
        }
    }

    public var formattedTraffic: String {
        let bytes = Double(sessionBytes)
        if bytes < 1024 {
            return "\(Int(bytes)) B"
        } else if bytes < 1024 * 1024 {
            return String(format: "%.0f KB", bytes / 1024.0)
        } else {
            return String(format: "%.2f MB", bytes / (1024.0 * 1024.0))
        }
    }

    public var latencyColor: Color {
        guard let ms = latencyMs else { return .secondary }
        if ms < 90 { return LFDesign.connected }
        if ms < 220 { return .orange }
        return LFDesign.destructive
    }
}

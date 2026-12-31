import Foundation
import Network
import Darwin
import SwiftUI

// Count response bytes on the wire for tracked requests, excluding local cache hits.
private final class ResponseMeter: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    didFinishCollecting metrics: URLSessionTaskMetrics) {
        let bytes = metrics.transactionMetrics.reduce(Int64(0)) { total, entry in
            entry.resourceFetchType == .networkLoad
                ? total + max(0, entry.countOfResponseBodyBytesReceived) : total
        }
        guard bytes > 0 else { return }
        Task { @MainActor in NetworkTelemetryMonitor.shared.record(bytes) }
    }
}

enum MetadataDownloads {
    static let session = URLSession(configuration: .default, delegate: ResponseMeter(), delegateQueue: nil)
}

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
    private var readings = ServiceLatency()
    public var latencyMs: Int? { readings.median }
    var latestMs: Int? { readings.samples.last }
    var latencyLabel: String {
        if connectionKind == .offline { return "—" }
        if let ms = latencyMs { return "\(ms) ms" }
        return isMeasuring || connectionKind == .unknown || nextProbe == 0 ? "測量中" : "無回應"
    }
    @ObservationIgnored private var probe: Task<Void, Never>?
    @ObservationIgnored private var nextProbe = 0.0
    @ObservationIgnored private var sampling: UUID?
    @ObservationIgnored private var economical = false
    public var sessionBytes: Int64 = 0
    public var isMeasuring: Bool = false

    private let pathMonitor = NWPathMonitor()
    private let monitorQueue = DispatchQueue(label: "com.yehzack.lyricsflowz.network-telemetry")
    private var started = false
    private var rate = DownloadRate()
    private(set) var deviceSpeed: String?
    private var interfaces: Set<String> = []

    nonisolated private static func totals(for names: Set<String>) -> [String: UInt32] {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let head else { return [:] }
        defer { freeifaddrs(head) }
        var totals: [String: UInt32] = [:]
        var cursor: UnsafeMutablePointer<ifaddrs>? = head
        while let current = cursor {
            let item = current.pointee
            cursor = item.ifa_next
            guard let addr = item.ifa_addr, Int32(addr.pointee.sa_family) == AF_LINK,
                  let raw = item.ifa_data, let label = item.ifa_name else { continue }
            let name = String(cString: label)
            guard names.contains(name) else { continue }
            totals[name] = raw.assumingMemoryBound(to: if_data.self).pointee.ifi_ibytes
        }
        return totals
    }

    func sampleWhileVisible() async {
        guard !Task.isCancelled else { return }
        let session = UUID()
        sampling = session
        defer {
            if sampling == session {
                sampling = nil
                probe?.cancel()
                probe = nil
                if isMeasuring { nextProbe = 0 }
                isMeasuring = false
            }
        }
        var meter = DeviceDownloadRate()
        deviceSpeed = nil
        while !Task.isCancelled && sampling == session {
            if ProcessInfo.processInfo.systemUptime >= nextProbe { measureLatency() }
            let totals = Self.totals(for: interfaces)
            if let speed = meter.sample(totals, at: ProcessInfo.processInfo.systemUptime) {
                deviceSpeed = speed > 0 && speed < 0.001 ? "<0.001 MB/s"
                    : String(format: speed > 0 && speed < 0.1 ? "%.3f MB/s" : "%.2f MB/s", speed)
            } else {
                deviceSpeed = nil
            }
            do { try await Task.sleep(for: .seconds(1)) } catch { return }
        }
    }
    private var expiry: Task<Void, Never>?
    private(set) var speed = "0.00 MB/s"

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
            let physical = Set(path.availableInterfaces.compactMap { link -> String? in
                switch link.type {
                case .wifi, .cellular, .wiredEthernet: return link.name
                default: return nil
                }
            })
            let limited = path.isConstrained || path.isExpensive
            Task { @MainActor [weak self] in
                guard let self else { return }
                let current: Set<String> = kind == .offline ? [] : physical
                if kind != self.connectionKind || current != self.interfaces {
                    self.invalidateProbe()
                    self.deviceSpeed = nil
                }
                self.economical = limited
                self.interfaces = current
                self.connectionKind = kind
                if kind == .offline {
                    self.clearRate()
                }
            }
        }
        pathMonitor.start(queue: monitorQueue)

    }

    private func clearRate() {
        expiry?.cancel()
        rate = DownloadRate()
        speed = "0.00 MB/s"
    }

    fileprivate func record(_ bytes: Int64) {
        sessionBytes += bytes
        guard connectionKind != .offline else { return }
        let now = ProcessInfo.processInfo.systemUptime
        rate.record(bytes: bytes, at: now)
        speed = rate.formatted(at: now)
        expiry?.cancel()
        expiry = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
                guard let self else { return }
                let value = self.rate.formatted(at: ProcessInfo.processInfo.systemUptime)
                if self.speed != value { self.speed = value }
                if value == "0.00 MB/s" { return }
            }
        }
    }

    private func invalidateProbe() {
        probe?.cancel()
        probe = nil
        readings = ServiceLatency()
        isMeasuring = false
        nextProbe = 0
    }

    /// End-to-end HTTPS response time, including connection setup when needed.
    public func measureLatency() {
        guard sampling != nil, connectionKind != .offline, connectionKind != .unknown, !isMeasuring,
              let url = URL(string: "https://lrclib.net/") else { return }
        isMeasuring = true
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 4)
        request.httpMethod = "HEAD"
        request.httpShouldHandleCookies = false
        probe = Task { [weak self] in
            let start = ProcessInfo.processInfo.systemUptime
            var sample: Int?
            do {
                let (_, response) = try await URLSession.shared.data(for: request)
                if let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) {
                    let seconds = ProcessInfo.processInfo.systemUptime - start
                    sample = max(1, Int((seconds * 1000).rounded()))
                }
            } catch { sample = nil }
            guard let self, !Task.isCancelled else { return }
            self.readings.record(sample)
            self.isMeasuring = false
            self.nextProbe = ProcessInfo.processInfo.systemUptime +
                (self.economical || ProcessInfo.processInfo.isLowPowerModeEnabled ? 60 : 30)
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

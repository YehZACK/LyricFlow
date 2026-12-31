import Foundation

/// A trailing one-second window. Use a monotonic clock so time changes and
/// long idle gaps don't leave stale rates on screen.
struct DownloadRate {
    private var samples: [(time: Double, bytes: Int64)] = []

    mutating func record(bytes: Int64, at time: Double) {
        samples.removeAll { $0.time <= time - 1 }
        if bytes > 0 { samples.append((time, bytes)) }
    }

    func formatted(at time: Double) -> String {
        let bytes = samples.reduce(Int64(0)) { sum, entry in
            entry.time > time - 1 && entry.time <= time ? sum + entry.bytes : sum
        }
        if bytes == 0 { return "0.00 MB/s" }
        if bytes < 1000 { return "<0.001 MB/s" }
        return String(format: bytes < 100_000 ? "%.3f MB/s" : "%.2f MB/s", Double(bytes) / 1_000_000)
    }
}

/// Aggregate physical interface counters without counting virtual tunnels again.
struct DeviceDownloadRate {
    private var previous: (time: Double, totals: [String: UInt32])?

    mutating func sample(_ totals: [String: UInt32], at now: Double) -> Double? {
        defer { previous = totals.isEmpty ? nil : (now, totals) }
        guard let last = previous, last.totals.keys == totals.keys else { return nil }
        let seconds = now - last.time
        guard seconds > 0, seconds < 4 else { return nil }
        var bytes = 0.0
        for (name, count) in totals {
            guard let before = last.totals[name] else { return nil }
            // Darwin if_data has 32-bit counters. Discard resets outside the wrap region.
            if count < before && (before < 0xF0000000 || count > 0x10000000) { return nil }
            bytes += Double(count &- before)
        }
        return bytes / seconds / 1_000_000
    }
}

/// The badge displays a median. Keep the most recent reading for the detail sheet.
struct ServiceLatency {
    private(set) var samples: [Int] = []

    mutating func record(_ milliseconds: Int?) {
        guard let milliseconds, milliseconds > 0 else {
            samples.removeAll()
            return
        }
        samples.append(milliseconds)
        if samples.count > 3 { samples.removeFirst() }
    }

    var median: Int? {
        guard !samples.isEmpty else { return nil }
        let values = samples.sorted()
        if values.count == 2 { return values[0] + (values[1] - values[0]) / 2 }
        return values[values.count / 2]
    }
}

struct DiscRotation {
    private var angle: Double = 0
    private var start: TimeInterval?

    private var speed = 90.0

    mutating func setRunning(_ running: Bool, at time: TimeInterval, period: Double = 4) {
        guard running != (start != nil) else { return }
        angle = degrees(at: time)
        speed = 360 / (period.isFinite && period > 0 ? period : 4)
        start = running ? time : nil
    }

    func degrees(at time: TimeInterval) -> Double {
        let seconds = start.map { max(0, time - $0) } ?? 0
        return (angle + seconds * speed).truncatingRemainder(dividingBy: 360)
    }
}

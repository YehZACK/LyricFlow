import Foundation

/// Five bins per range. The two crossovers are at 250 Hz and 2 kHz.
struct LyricSpectrum {
    static let edges = [35, 65, 95, 135, 185, 250, 390, 590, 900, 1350, 2000,
                        3000, 4400, 6400, 9500, 15000].map { Double($0) }
    static let count = 2048
    static let silence = Array(repeating: 0.0, count: 15)
    private static let window = (0..<count).map { i in
        0.5 - 0.5 * cos(2 * Double.pi * Double(i) / Double(count - 1))
    }
    private var levels = silence
    private var samples: [Float] = []

    mutating func receive(_ input: [Float], rate: Double) -> [Double]? {
        guard rate > 0, rate.isFinite else { return nil }
        samples.append(contentsOf: input)
        guard samples.count >= Self.count else { return nil }
        let n = Self.count
        let frame = samples.suffix(n)
        let mean = Double(frame.reduce(0, +)) / Double(n)
        var x = zip(frame, Self.window).map { (Double($0.0) - mean) * $0.1 }
        samples.removeAll(keepingCapacity: true)
        var y = Array(repeating: 0.0, count: n)
        // Radix-2 FFT, computed off the audio callback.
        var j = 0
        for i in 1..<n {
            var bit = n >> 1
            while j & bit != 0 { j ^= bit; bit >>= 1 }
            j ^= bit
            if i < j { x.swapAt(i, j) }
        }
        var width = 2
        while width <= n {
            let step = -2 * Double.pi / Double(width)
            let c = cos(step), s = sin(step)
            for start in stride(from: 0, to: n, by: width) {
                var a = 1.0, b = 0.0
                for k in start..<(start + width / 2) {
                    let l = k + width / 2
                    let u = a * x[l] - b * y[l], v = b * x[l] + a * y[l]
                    x[l] = x[k] - u
                    y[l] = y[k] - v
                    x[k] += u
                    y[k] += v
                    (a, b) = (a * c - b * s, a * s + b * c)
                }
            }
            width *= 2
        }
        var power = Self.silence
        var band = 0
        for k in 1..<(n / 2) {
            let hz = rate * Double(k) / Double(n)
            if hz < Self.edges[0] { continue }
            while band < power.count && hz >= Self.edges[band + 1] { band += 1 }
            if band == power.count { break }
            power[band] += x[k] * x[k] + y[k] * y[k]
        }
        for i in power.indices {
            let amplitude = sqrt(power[i]) * 4 / Double(n)
            let target = min(1, max(0, (20 * log10(max(1e-8, amplitude)) + 67) / 56))
            let release = i < 5 ? 0.22 : (i < 10 ? 0.32 : 0.45)
            levels[i] += (target - levels[i]) * (target > levels[i] ? 0.84 : release)
        }
        return levels
    }
}

/// Three bottom-aligned meters. Stream animations are illustrative, not PCM readings.
enum PlaybackBars {
    static func height(band: Int, time: Double, vocal: Double, measured: [Double]?,
                       playing: Bool, reduceMotion: Bool) -> CGFloat {
        guard playing else { return 3 }
        if reduceMotion { return [16, 7, 12][band] }
        let level: Double
        if let measured, measured.count == 15 {
            let start = band * 5
            level = measured[start..<(start + 5)].max() ?? 0
        } else {
            let phase = Double(band) * 2.15
            let pulse = sin(time * (7.4 + Double(band) * 1.9) + phase)
            let sway = sin(time * 4.3 - phase)
            let energy = 0.52 + 0.33 * pulse + 0.15 * sway
            level = band == 1 ? energy * 0.65 + vocal * 0.35 : energy
        }
        return 3 + 15 * CGFloat(min(1, max(0, level)))
    }
}

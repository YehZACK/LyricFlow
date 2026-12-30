import Foundation
@main struct SpectrumChecks {
    static func main() {
        for rate in [44100.0, 48000.0] {
            for (group, hz) in [94.0, 750, 6000].enumerated() {
                var analyzer = LyricSpectrum()
                let tone = (0..<2048).map { i in Float(0.1 * sin(2 * .pi * hz * Double(i) / rate)) }
                precondition(analyzer.receive(Array(tone.prefix(512)), rate: rate) == nil)
                let levels = analyzer.receive(Array(tone.dropFirst(512)), rate: rate)!
                let peak = levels.firstIndex(of: levels.max()!)!
                precondition(peak / 5 == group && levels[peak] > 0.55)
                for i in 0..<15 where i/5 != group { precondition(levels[i] < 0.08) }
                for _ in 0..<24 {
                    _ = analyzer.receive(Array(repeating: 0, count: 2048), rate: rate)
                }
                let quiet = analyzer.receive(Array(repeating: 0.1, count: 2048), rate: rate)!
                precondition(quiet.max()! < 0.01)
                print(rate, hz, "Hz peak", peak, "OK")
            }
        }
    }
}

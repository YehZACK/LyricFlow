import Foundation

@main
struct DashboardChecks {
    static func main() {
        var latency = ServiceLatency()
        precondition(latency.median == nil)
        latency.record(98)
        precondition(latency.median == 98)
        latency.record(102)
        precondition(latency.median == 100)
        latency.record(890)
        precondition(latency.median == 102)
        latency.record(85)
        precondition(latency.samples == [102, 890, 85] && latency.median == 102)
        latency.record(nil)
        precondition(latency.samples.isEmpty && latency.median == nil)
        latency.record(64)
        precondition(latency.median == 64)
        var disc = DiscRotation()
        disc.setRunning(true, at: 100)
        disc.setRunning(true, at: 100.5)
        precondition(disc.degrees(at: 101) == 90)
        disc.setRunning(false, at: 101)
        precondition(disc.degrees(at: 500) == 90)
        disc.setRunning(true, at: 500)
        precondition(disc.degrees(at: 503) == 0)
        print("PASS latency median, spike, timeout, reset, disc pause and resume")
        var vinyl = DiscRotation()
        vinyl.setRunning(true, at: 100, period: 8)
        precondition(vinyl.degrees(at: 102) == 90)
        vinyl.setRunning(false, at: 104, period: 8)
        precondition(vinyl.degrees(at: 108) == 180)
        vinyl.setRunning(true, at: 110, period: 8)
        precondition(vinyl.degrees(at: 114) == 0)
        print("PASS source vinyl 8s rotation, pause and resume")
        var rate = DownloadRate()
        precondition(rate.formatted(at: 0) == "0.00 MB/s")
        rate.record(bytes: 200, at: 0)
        precondition(rate.formatted(at: 0.5) == "<0.001 MB/s")
        rate.record(bytes: 1_250_000, at: 1)
        rate.record(bytes: 500_000, at: 1.5)
        precondition(rate.formatted(at: 1.8) == "1.75 MB/s")
        precondition(rate.formatted(at: 2) == "0.50 MB/s")
        precondition(rate.formatted(at: 2.5) == "0.00 MB/s")
        print("PASS download rate in decimal MB/s, aggregation, idle reset")

        let picture = CGSize(width: 1000, height: 1000)
        let card = CGSize(width: 360, height: 208)
        for face in [CGRect(x: 0.3, y: 0.02, width: 0.25, height: 0.31),
                     CGRect(x: 0.12, y: 0.61, width: 0.78, height: 0.35),
                     CGRect(x: 0.23, y: 0.12, width: 0.5, height: 0.72)] {
            let crop = ArtistFraming(image: picture, canvas: card, faces: face)
            let output = crop.frame
            precondition(output.minY + face.minY * output.height >= 0)
            precondition(output.minY + face.maxY * output.height <= card.height)
            precondition(output.minX + face.minX * output.width >= 0)
            precondition(output.minX + face.maxX * output.width <= card.width)
            precondition(crop.needsBackdrop == (face.height > 0.5))
        }
        print("PASS solo, group and close-up framing")

        for band in 0..<3 {
            var samples = LyricSpectrum.silence
            samples[band * 5 + 4] = 1
            for i in 0..<3 {
                let value = PlaybackBars.height(band: i, time: 0, vocal: 0, measured: samples, playing: true, reduceMotion: false)
                precondition(value == (i == band ? 18 : 3))
            }
            for t in 0...500 {
                for state in [true, false] {
                    let value = PlaybackBars.height(band: band, time: Double(t) / 30, vocal: 0.75, measured: nil, playing: state, reduceMotion: false)
                    precondition((3...18).contains(value) && (state || value == 3))
                }
            }
        }
        print("PASS three bars, spectrum mapping, playback, pause")
    }
}

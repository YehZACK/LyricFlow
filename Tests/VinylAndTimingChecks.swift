import Foundation

@main
enum VinylAndTimingChecks {
    static func main() {
        let clock = SyncClockEngine()
        let date = Date(timeIntervalSinceReferenceDate: 0)
        let track = PlaybackSnapshot(trackID: "a", title: "A", artist: "Test", duration: 50,
                                     currentPosition: 0, isPlaying: true, source: .appleMusic, referenceDate: date)
        let doc = LyricsDocument(id: "a", trackTitle: "A", artist: "Test", duration: 50, sourceName: "test",
            lines: [0.0, 1.014, 1.050, 1.061, 2.0].map { LyricLine(startTime: $0, endTime: $0 + 0.1, text: "cue") },
            isSynced: true)
        func index(_ time: Double, _ ms: Double = 0) -> Int? {
            clock.activeLineIndex(in: doc, snapshot: track, trackOffsetMs: ms, at: date.addingTimeInterval(time))
        }
        precondition(index(0, -100) == nil && index(0.1, -100) == 0)
        precondition(index(1.013) == 0 && index(1.014) == 1)
        precondition(index(1.050) == 2 && index(1.061) == 3)
        precondition(index(1.92, 100) == 4 && index(0.2) == 0)
        let wake = SyncClockEngine.nextTick(document: doc, index: 0, snapshot: track,
                                             offsetMs: 0, now: date.addingTimeInterval(1))
        precondition(abs(wake - 0.014) < 0.00001)
        let pause = PlaybackSnapshot(trackID: "a", title: "A", artist: "Test", duration: 50,
                                     currentPosition: 1.012, isPlaying: false, source: .spotify)
        precondition(clock.activeLineIndex(in: doc, snapshot: pause, at: date.addingTimeInterval(40)) == 0)
        precondition(SyncClockEngine.nextTick(document: doc, index: 0, snapshot: pause, offsetMs: 0) == 0.05)
        print("PASS cue boundary, rapid repeats, backward seek, paused clock and offsets")

        for rate in [15.0, 30.0] {
            var state = VinylMotion()
            for _ in 0..<Int(rate * 5) { state.advance(dt: 1/rate, spinning: true, gx: 0.6, gy: -0.45) }
            precondition(abs(state.phase - Double.pi / 2) < 0.001)
            precondition(abs(state.x - 0.6) < 0.001 && abs(state.y + 0.45) < 0.001)
            let paused = state.phase
            state.advance(dt: 1/rate, spinning: false, ax: 2, az: 1.2)
            precondition(state.energy > 0.9 && state.phase == paused)
            for _ in 0..<Int(rate * 4) { state.advance(dt: 1/rate, spinning: false) }
            precondition(abs(state.x) < 0.001 && abs(state.y) < 0.001 && state.energy < 0.001)
            for i in 0..<2000 {
                state.advance(dt: 1/rate, spinning: true, gx: sin(Double(i)), gy: 0.8, ax: 10, ay: -10)
                precondition(abs(state.x) <= 1 && abs(state.y) <= 1 && state.energy <= 1)
            }
        }
        precondition(VinylFinish.allCases.count == 5)
        print("PASS tilt, shake impulse, decay, stability, play/pause at 15 and 30 Hz")

        let input = CGSize(width: 1200, height: 630)
        let circle = CGSize(width: 100, height: 100)
        for box in [CGRect(x: 0.1, y: 0.18, width: 0.8, height: 0.42),
                    CGRect(x: 0.9, y: 0.2, width: 0.08, height: 0.12)] {
            let crop = ArtistFraming(image: input, canvas: circle, faces: box, circular: true).frame
            for x in [box.minX, box.maxX] {
                for y in [box.minY, box.maxY] {
                    precondition(hypot(crop.minX + x * crop.width - 50, crop.minY + y * crop.height - 50) <= 46.01)
                }
            }
        }
        print("PASS circular framing for wide groups and off-center portraits")
    }
}

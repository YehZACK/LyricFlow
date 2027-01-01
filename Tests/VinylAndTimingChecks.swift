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
            precondition(abs(state.phase - 4.85 * Double.pi / 10) < 0.001)
            precondition(abs(state.x - 0.6) < 0.001 && abs(state.y + 0.45) < 0.001)
            let paused = state.phase
            state.advance(dt: 1/rate, spinning: false, ax: 2, az: 1.2)
            precondition(state.energy > 0.9 && state.phase > paused && state.speed > 0 && state.speed < 1)
            for _ in 1..<Int(ceil(rate * 0.38)) { state.advance(dt: 1/rate, spinning: false) }
            let parked = state.phase
            precondition(state.speed == 0 && abs(parked - paused - 0.19 * Double.pi / 10) < 0.00001)
            for _ in 0..<Int(rate * 4) { state.advance(dt: 1/rate, spinning: false) }
            precondition(abs(state.x) < 0.001 && abs(state.y) < 0.001 && state.energy < 0.001)
            precondition(state.phase == parked)
            state.advance(dt: 1/rate, spinning: true)
            let restart = state.speed
            precondition(state.phase > parked && restart > 0 && restart < 1)
            state.advance(dt: 1/rate, spinning: false)
            precondition(state.speed < restart && state.speed > 0)
            state.advance(dt: 1/rate, spinning: true)
            precondition(state.speed > restart)
            state.stopMotor()
            precondition(state.speed == 0)
            for i in 0..<2000 {
                state.advance(dt: 1/rate, spinning: true, gx: sin(Double(i)), gy: 0.8, ax: 10, ay: -10)
                precondition(abs(state.x) <= 1 && abs(state.y) <= 1 && state.energy <= 1)
            }
        }
        precondition(VinylMotion.armDegrees(playing: false, progress: 0.7) == 0)
        for step in 0...100 {
            let angle = VinylMotion.armDegrees(playing: true, progress: Double(step) / 100) * .pi / 180
            let r = hypot(0.545 - 0.585 * sin(angle), -0.324 + 0.585 * cos(angle) - 0.024)
            precondition(r > 0.27 && r < 0.50)
        }
        print("PASS arm travel, 380ms coast, rapid pause/resume, inactive motor")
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

        let n = VinylPortraitMat.side
        func sample(_ radius: Double, transparent: Bool = false, square: Bool = false) -> [UInt8] {
            var bytes = [UInt8]()
            for y in 0..<n {
                for x in 0..<n {
                    let dx = Double(x) + 0.5 - Double(n) / 2
                    let dy = Double(y) + 0.5 - Double(n) / 2
                    let distance = square ? max(abs(dx), abs(dy)) : hypot(dx, dy)
                    if distance <= radius {
                        bytes += [124, 72, 40, 255]
                    } else {
                        bytes += transparent ? [0, 0, 0, 0] : [246, 246, 248, 255]
                    }
                }
            }
            return bytes
        }
        for radius: Double in [36, 44, 54, 59] {
            for transparent in [false, true] {
                let cut = VinylPortraitMat.fraction(sample(radius, transparent: transparent))! * CGFloat(n) / 2
                precondition(cut < radius && cut >= radius - 3)
            }
        }
        precondition(VinylPortraitMat.fraction(sample(44, square: true)) == nil)
        precondition(VinylPortraitMat.fraction(sample(90)) == nil)
        precondition(VinylPortraitMat.fraction(sample(0)) == nil)
        precondition(VinylPortraitMat.fraction([]) == nil)
        print("PASS white and transparent portrait mats, normal photos, square and empty inputs")
    }
}

import Foundation

enum VinylFinish: String, CaseIterable, Identifiable {
    case classic, crystal, liquid, glitter, aurora
    var id: String { rawValue }
    var name: String {
        switch self {
        case .classic: return "經典"
        case .crystal: return "透明"
        case .liquid: return "流體"
        case .glitter: return "亮粉"
        case .aurora: return "極光"
        }
    }
    var reactive: Bool { self == .liquid || self == .glitter || self == .aurora }
}

/// Screen-space tilt and a damped impulse. Input is in g, time is monotonic.
struct VinylMotion {
    private(set) var x = 0.0, y = 0.0, energy = 0.0
    private var vx = 0.0, vy = 0.0
    private(set) var phase = 0.0
    private(set) var speed = 0.0

    mutating func stopMotor() { speed = 0 }

    static func armDegrees(playing: Bool, progress: Double) -> Double {
        guard playing else { return 0 }
        return 12 + 16 * (progress.isFinite ? min(1, max(0, progress)) : 0)
    }

    // Integrate the ramp, including the fraction of a frame after it reaches
    // its target. Reversals retain both the current angle and angular speed.
    private mutating func drive(dt: Double, spinning: Bool) {
        let target = spinning ? 1.0 : 0.0
        let ramp = spinning ? 0.30 : 0.38
        let timeToTarget = abs(target - speed) * ramp
        let changing = min(dt, timeToTarget)
        let next = dt >= timeToTarget ? target : speed + (spinning ? changing : -changing) / ramp
        let turn = (speed + next) * 0.5 * changing + target * (dt - changing)
        phase = (phase + turn * .pi / 10).truncatingRemainder(dividingBy: .pi * 2)
        speed = next
    }

    mutating func advance(dt seconds: Double, spinning: Bool, gx: Double = 0, gy: Double = 0,
                          ax: Double = 0, ay: Double = 0, az: Double = 0) {
        guard seconds.isFinite, seconds > 0 else { return }
        let dt = min(seconds, 0.067)
        drive(dt: dt, spinning: spinning)
        guard gx.isFinite, gy.isFinite, ax.isFinite, ay.isFinite, az.isFinite else { return }
        func bound(_ a: Double) -> Double { min(1, max(-1, a)) }
        let impulse = min(1, max(0, sqrt(ax * ax + ay * ay + az * az) - 0.045) * 1.6)
        energy = max(impulse, energy * exp(-2.6 * dt))
        // Short substeps keep the spring stable at both normal and low-power rates.
        let steps = Int(ceil(dt * 90))
        let h = dt / Double(steps)
        for _ in 0..<steps {
            vx += (58 * (bound(gx) - x) - 9 * vx - 130 * bound(ax)) * h
            vy += (58 * (bound(gy) - y) - 9 * vy - 130 * bound(ay)) * h
            x = bound(x + vx * h)
            y = bound(y + vy * h)
        }
    }
}

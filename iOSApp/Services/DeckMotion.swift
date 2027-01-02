import Foundation

enum DeckDirection: Int {
    case next = -1, previous = 1

    static func swipe(x: Double, y: Double, predicted: Double) -> Self? {
        guard abs(x) > abs(y) * 1.4, abs(x) >= 22,
              abs(x) >= 48 || (x * predicted > 0 && abs(predicted) > 100) else { return nil }
        return x < 0 ? .next : .previous
    }
}

struct DeckNavigation {
    private var last: String?
    private var pending: (direction: DeckDirection, deadline: Double)?

    mutating func request(_ direction: DeckDirection, now: Double) {
        pending = (direction, now + 5)
    }

    mutating func change(from: String?, to: String, now: Double) -> DeckDirection {
        defer { last = from; pending = nil }
        if let pending, pending.deadline >= now { return pending.direction }
        return to == last ? .previous : .next
    }
}

struct DeckMotion {
    static let parked = 0.15, clear = 0.45, enter = 0.57, landed = 0.97, finished = 1.22
    let travel: Double
    let tuck: Double
    let outgoing: Bool
    let contact: Double

    init(elapsed t: Double, direction: DeckDirection) {
        func clamp(_ v: Double) -> Double { min(1, max(0, v)) }
        func smooth(_ v: Double) -> Double { let x = clamp(v); return x * x * (3 - 2 * x) }
        let sign = Double(direction.rawValue)
        outgoing = t < Self.clear
        if outgoing {
            tuck = smooth((t - Self.parked) / (Self.clear - Self.parked))
            travel = sign * tuck
            contact = 1 - smooth(t / Self.parked)
        } else {
            let rest = 1 - clamp((t - Self.enter) / (Self.landed - Self.enter))
            tuck = rest * rest
            travel = -sign * rest * rest * rest
            contact = smooth((t - Self.landed) / (Self.finished - Self.landed))
        }
    }
}

/// Continuous angle even when paused halfway through acceleration.
struct DeckMotor {
    private var base = 0.0, initial = 0.0, start = 0.0
    private(set) var running = false
    private func velocity(at t: Double) -> Double {
        let delta = max(0, t - start) / 0.25
        return running ? min(1, initial + delta) : max(0, initial - delta)
    }
    func angle(at t: Double) -> Double {
        let dt = max(0, t - start)
        let ramp = min(dt, (running ? 1 - initial : initial) * 0.25)
        let swept = (initial + velocity(at: t)) * 0.5 * ramp + (running ? dt - ramp : 0)
        return (base + 24 * swept).truncatingRemainder(dividingBy: 360)
    }
    mutating func set(_ playing: Bool, at t: Double) {
        guard playing != running else { return }
        base = angle(at: t)
        initial = velocity(at: t)
        start = t
        running = playing
    }
}

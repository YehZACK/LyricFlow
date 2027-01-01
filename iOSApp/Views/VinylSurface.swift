import Combine
import CoreMotion
import SwiftUI

/// Keep the label and record on the same motor. The arm pivots independently.
struct VinylSurface<Label: View>: View {
    let finish: VinylFinish
    let tint: RadioRGB
    let visible: Bool
    let playing: Bool
    let motionEnabled: Bool
    let label: Label
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.scenePhase) private var phase
    @State private var movement = VinylMotion()
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    private struct Mode: Equatable {
        let active: Bool
        let spin: Bool
        let sense: Bool
        let lowPower: Bool
    }

    var body: some View {
        let active = visible && phase == .active && !reduce
        let mode = Mode(active: active, spin: active && playing,
                        sense: active && playing && motionEnabled && finish.reactive,
                        lowPower: lowPower)
        let surface = VinylPaint(finish: finish, tint: tint, state: movement)
        Canvas { context, size in
            surface.draw(&context, diameter: size.width)
        }
        .overlay { RecordGrooves() }
        .overlay { label.rotationEffect(.radians(movement.phase)) }
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Color.white.opacity(0.38), lineWidth: 0.8))
        .shadow(color: .black.opacity(0.45), radius: 9, x: 0, y: 7)
        .task(id: mode) { await run(mode) }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .accessibilityHidden(true)
    }

    @MainActor private func run(_ mode: Mode) async {
        guard mode.active else {
            movement.stopMotor()
            return
        }
        guard mode.spin || movement.speed > 0 else { return }
        let interval = 1.0 / (mode.lowPower ? 15.0 : 30.0)
        let sensor = mode.sense ? CMMotionManager() : nil
        if let sensor, sensor.isDeviceMotionAvailable {
            sensor.deviceMotionUpdateInterval = interval
            sensor.startDeviceMotionUpdates()
        }
        defer { sensor?.stopDeviceMotionUpdates() }
        var previous = ProcessInfo.processInfo.systemUptime
        while !Task.isCancelled {
            do { try await Task.sleep(for: .seconds(interval)) } catch { return }
            let now = ProcessInfo.processInfo.systemUptime
            let sample = sensor?.deviceMotion
            let g = sample?.gravity
            let a = sample?.userAcceleration
            var x = g?.x ?? 0, y = -(g?.y ?? 0)
            var ax = a?.x ?? 0, ay = -(a?.y ?? 0)
            if sample != nil {
                switch UIDevice.current.orientation {
                case .landscapeLeft: (x, y, ax, ay) = (y, -x, ay, -ax)
                case .landscapeRight: (x, y, ax, ay) = (-y, x, -ay, ax)
                default: break
                }
            }
            movement.advance(dt: now - previous, spinning: mode.spin, gx: x, gy: y,
                             ax: ax, ay: ay, az: a?.z ?? 0)
            previous = now
            if !mode.spin && movement.speed == 0 { return }
        }
    }
}

private struct RecordGrooves: View {
    var body: some View {
        Canvas { context, size in
            let d = size.width
            for i in 0..<48 {
                let inset = d * (0.012 + CGFloat(i) * 0.00485)
                let ring = Path(ellipseIn: CGRect(origin: .zero, size: size).insetBy(dx: inset, dy: inset))
                let band = i % 12 == 0
                let ink = i % 2 == 0 ? Color.white : Color.black
                context.stroke(ring, with: .color(ink.opacity(band ? 0.26 : 0.105)), lineWidth: band ? 0.8 : 0.4)
            }
        }
        .allowsHitTesting(false)
    }
}

/// Draw in a 200-unit coordinate system. Stable seeds keep flecks attached to
/// the pressing rather than replacing them with random noise on each frame.
struct VinylPaint {
    let finish: VinylFinish
    let tint: RadioRGB
    let state: VinylMotion

    func draw(_ ctx: inout GraphicsContext, diameter: CGFloat) {
        guard diameter > 0 else { return }
        let scale = diameter / 200
        ctx.scaleBy(x: scale, y: scale)
        ctx.translateBy(x: 100, y: 100)
        let disc = Path(ellipseIn: CGRect(x: -100, y: -100, width: 200, height: 200))
        ctx.clip(to: disc)
        let depth: Double
        switch finish {
        case .classic: depth = 0.82
        case .glitter: depth = 0.64
        case .crystal: depth = 0.14
        case .liquid, .aurora: depth = 0.49
        }
        let base = tint.mixed(with: RadioRGB(0x10111B), fraction: depth)
        let pearl = tint.mixed(with: RadioRGB(0xFFFFFF), fraction: 0.56).color
        let dark = base.mixed(with: RadioRGB(0x000000), fraction: 0.42).color
        let body = Gradient(colors: [dark, base.color, dark, base.color])
        ctx.fill(disc, with: .radialGradient(body, center: .zero, startRadius: 44, endRadius: 100))
        var rotating = ctx
        rotating.rotate(by: .radians(state.phase))
        switch finish {
        case .liquid: drawLiquid(&rotating, pearl: pearl)
        case .glitter: drawGlitter(&rotating, pearl: pearl)
        case .aurora:
            let sheen = Gradient(colors: [tint.color, .cyan, .indigo, .pink, pearl, tint.color])
            rotating.opacity = 0.74
            rotating.fill(disc, with: .conicGradient(sheen, center: .zero, angle: .radians(state.x + state.y * 0.55)))
        case .classic, .crystal:
            let crystal = finish == .crystal
            let gloss = Gradient(colors: [.clear, pearl.opacity(crystal ? 0.7 : 0.26), .clear, .clear,
                                           tint.color.opacity(0.38), .clear, .clear])
            rotating.fill(disc, with: .conicGradient(gloss, center: .zero, angle: .radians(-0.34)))
        }
        let gleam = Gradient(colors: [.clear, .white.opacity(0.26), .clear, .clear, .black.opacity(0.22),
                                      .clear, .white.opacity(0.16), .clear, .clear])
        ctx.fill(disc, with: .conicGradient(gleam, center: .zero, angle: .radians(-2.9 + state.x * 0.33)))
        ctx.stroke(disc, with: .color(.white.opacity(0.23)), lineWidth: 4)
    }

    private func drawLiquid(_ ctx: inout GraphicsContext, pearl: Color) {
        // Rotate the screen-space gravity vector into the spinning disc.
        let a = state.phase
        let x = state.x * cos(a) + state.y * sin(a)
        let y = state.y * cos(a) - state.x * sin(a)
        var pool = Path()
        for i in 0..<200 {
            let t = Double(i) * .pi / 100
            let pull = x * cos(t) + y * sin(t)
            let lobe = sin(5 * t + 2 * a + pull) + 0.58 * cos(8 * t - a)
            let ripple = (4 + state.energy * 12) * sin(11 * t - 4 * a + 2 * pull)
            let radius = 74 + 15 * lobe + ripple + 15 * pull
            let p = CGPoint(x: radius * cos(t), y: radius * sin(t))
            if i == 0 { pool.move(to: p) } else { pool.addLine(to: p) }
        }
        pool.closeSubpath()
        let liquid = Gradient(colors: [pearl, tint.color, tint.mixed(with: RadioRGB(0x12121C), fraction: 0.16).color])
        ctx.fill(pool, with: .linearGradient(liquid, startPoint: CGPoint(x: -80, y: -90), endPoint: CGPoint(x: 53, y: 90)))
        ctx.stroke(pool, with: .color(.white.opacity(0.39)), lineWidth: 0.85)
        for i in 0..<18 {
            let t = Double(i) * 2.4
            let distance = 81 + 13 * sin(t * 3 + a + state.energy)
            let r = 1.4 + 3.7 * abs(sin(t))
            let dx = distance * cos(t) + x * 9
            let dy = distance * sin(t) + y * 9
            let bead = Path(ellipseIn: CGRect(x: dx - r, y: dy - r, width: r * 2, height: r * 2))
            ctx.fill(bead, with: .color(i % 3 == 0 ? .black.opacity(0.32) : pearl.opacity(0.72)))
            ctx.stroke(bead, with: .color(.white.opacity(0.34)), lineWidth: 0.55)
        }
    }

    private func drawGlitter(_ ctx: inout GraphicsContext, pearl: Color) {
        for i in 0..<235 {
            let n = Double(i)
            let angle = n * 2.39996323
            let spread = 4 + 8 * state.energy
            let r = 51 + 45 * (n * 0.61803).truncatingRemainder(dividingBy: 1)
            let parallax = spread * (0.55 + 0.45 * sin(n * 7))
            let px = r * cos(angle) + parallax * (state.x * cos(state.phase) + state.y * sin(state.phase))
            let py = r * sin(angle) + parallax * (state.y * cos(state.phase) - state.x * sin(state.phase))
            let light = angle + state.phase * 5 + px * state.x * 0.08 + py * state.y * 0.08
            let shine = pow(max(0, sin(light + state.energy * 5)), 9)
            let size = 0.36 + 0.46 * abs(cos(angle)) + shine * 0.64
            let ink = i % 4 == 0 ? pearl : Color.white
            let rect = CGRect(x: px - size, y: py - size, width: 2 * size, height: 2 * size)
            ctx.fill(Path(ellipseIn: rect), with: .color(ink.opacity(0.3 + 0.7 * shine)))
            if shine > 0.85 && i % 3 == 0 {
                var rays = Path()
                rays.move(to: CGPoint(x: px - 3, y: py))
                rays.addLine(to: CGPoint(x: px + 3, y: py))
                rays.move(to: CGPoint(x: px, y: py - 4))
                rays.addLine(to: CGPoint(x: px, y: py + 4))
                ctx.stroke(rays, with: .color(.white.opacity(shine)), lineWidth: 0.6)
            }
        }
    }
}

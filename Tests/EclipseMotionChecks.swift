import Foundation

@main
struct EclipseMotionChecks {
    static func main() {
        let sun = EclipseMotion(-0.1)
        let ring = EclipseMotion(0.5)
        let moon = EclipseMotion(1.1)
        precondition(sun.progress == 0 && sun.rays == 1 && sun.rightHint == 1 && sun.night == 0)
        precondition(ring.glint == 1 && ring.halo == 1 && ring.rays == 0 && ring.crescent == 0)
        precondition(ring.leftHint == 0 && ring.rightHint == 0)
        precondition(moon.progress == 1 && moon.crescent == 1 && moon.leftHint == 1 && moon.night == 1)

        precondition(MoonArcs(radius: 9.5, fraction: 0) == nil)
        for step in 1...1000 {
            let radius: CGFloat = 9.5
            let arc = MoonArcs(radius: radius, fraction: CGFloat(step) / 1000)!
            for sign in [-1.0, 1.0] {
                let a = arc.axis + sign * arc.outerAngle
                let b = arc.axis + sign * arc.innerAngle
                let x = radius * cos(a) - (arc.shift + arc.innerRadius * cos(b))
                let y = radius * sin(a) - (-arc.shift + arc.innerRadius * sin(b))
                precondition(hypot(x, y) < 0.000001)
            }
            precondition(arc.outerAngle > 0 && arc.outerAngle < arc.innerAngle && arc.innerAngle < .pi)
        }
        print("PASS crescent tips coincide at 1000 transition positions")
        var last = sun
        for index in 0...1000 {
            let phase = EclipseMotion(CGFloat(index) / 1000)
            let channels = [phase.night, phase.rays, phase.halo, phase.glint,
                            phase.crescent, phase.leftHint, phase.rightHint]
            precondition(channels.allSatisfy { (0...1).contains($0) })
            precondition(phase.night >= last.night && phase.rays <= last.rays && phase.crescent >= last.crescent)
            precondition(phase.rays * phase.crescent == 0 && phase.leftHint * phase.rightHint == 0)
            precondition(phase.glint == 0 || phase.halo > 0.9)
            last = phase
        }
        precondition(!EclipseMotion.isHorizontal(CGSize(width: -8, height: 32)))
        precondition(!EclipseMotion.isHorizontal(CGSize(width: 16, height: -16)))
        precondition(EclipseMotion.isHorizontal(CGSize(width: -36, height: -12)))
        for travel: CGFloat in [64, 92, 130, 154] {
            for direction: CGFloat in [-1, 1] {
                let start: CGFloat = direction > 0 ? 0 : 1
                func target(_ distance: CGFloat, _ velocity: CGFloat) -> Bool {
                    let end = EclipseMotion.dragged(from: start, by: direction * distance * travel, travel: travel)
                    return EclipseMotion.settlesDark(end, projection: direction * velocity)
                }
                precondition(target(0.05, 10) == (start == 1))
                precondition(target(0.46, 0.1) == (start == 0))
                precondition(target(0.55, -0.1) == (start == 1))
                precondition(target(0.55, 0) == (start == 0))
                precondition(target(1.5, 0) == (start == 0))
            }
        }
        print("PASS eclipse motion, bounds, scroll direction, drag settling and reversals")
    }
}

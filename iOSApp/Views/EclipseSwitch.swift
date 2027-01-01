import SwiftUI

/// A single interpolated value drives both the glass lens and the light behind it.
struct EclipseSwitch: View, Animatable {
    var progress: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.colorSchemeContrast) private var contrast

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    private static let inset: CGFloat = 4

    static func travel(in width: CGFloat) -> CGFloat {
        max(1, width / 2 - inset)
    }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let step = Self.travel(in: size.width)
            let height = max(1, size.height - 2 * Self.inset)
            let phase = EclipseMotion(progress)
            ZStack {
                backdrop(phase)
                hint("sun.max", color: .white, amount: phase.leftHint, height: height)
                    .offset(x: -step / 2)
                hint("moon", color: .black, amount: phase.rightHint, height: height)
                    .offset(x: step / 2)
                lens(phase, width: step, height: height)
                    .offset(x: (phase.progress - 0.5) * step)
            }
            .frame(width: size.width, height: size.height)
        }
    }

    private func hint(_ symbol: String, color: Color, amount: CGFloat, height: CGFloat) -> some View {
        Image(systemName: symbol)
            .font(.system(size: height * 0.39, weight: .regular))
            .foregroundStyle(color)
            .opacity(Double(amount) * (contrast == .increased ? 1 : 0.72))
    }

    private func backdrop(_ phase: EclipseMotion) -> some View {
        // A warm diagonal ribbon provides actual content for clear glass to refract.
        let day = LinearGradient(colors: [
            Color(red: 0.66, green: 0.57, blue: 0.50),
            Color(red: 0.90, green: 0.83, blue: 0.74),
            Color(red: 0.79, green: 0.71, blue: 0.64)
        ], startPoint: .topLeading, endPoint: .bottomTrailing)
        let night = LinearGradient(colors: [
            Color(red: 0.23, green: 0.20, blue: 0.18),
            Color(red: 0.085, green: 0.075, blue: 0.074),
            Color(red: 0.19, green: 0.16, blue: 0.14)
        ], startPoint: .topLeading, endPoint: .bottomTrailing)
        return ZStack {
            day
            night.opacity(Double(phase.night))
            if !solid {
                LinearGradient(stops: [
                    .init(color: .clear, location: 0.40),
                    .init(color: .white.opacity(0.10), location: 0.66),
                    .init(color: .white.opacity(0.44), location: 0.76),
                    .init(color: .clear, location: 0.80)
                ], startPoint: .topLeading,
                endPoint: UnitPoint(x: 1 - 0.22 * phase.progress, y: 1))
            }
        }
        .clipShape(Capsule())
        .overlay {
            Capsule().strokeBorder(Color.primary.opacity(contrast == .increased ? 0.65 : 0.18), lineWidth: 1)
        }
    }

    private func lens(_ phase: EclipseMotion, width: CGFloat, height: CGFloat) -> some View {
        Capsule()
            .fill(Color(white: 0.91 - 0.82 * Double(phase.night)).opacity(solid ? 1 : 0.25))
            .frame(width: width, height: height)
            .modifier(EclipseGlass(solid: solid))
            .overlay {
                if solid || contrast == .increased {
                    Capsule().strokeBorder(phase.night > 0.5 ? Color.white : Color.black, lineWidth: 1.5)
                }
            }
            .shadow(color: .black.opacity(0.24), radius: 3, y: 1.5)
            .overlay {
                EclipseGlyph(phase: phase)
                    .frame(width: height * 1.08, height: height * 1.08)
                    .allowsHitTesting(false)
            }
    }
}

private struct EclipseGlass: ViewModifier {
    let solid: Bool

    @ViewBuilder func body(content: Content) -> some View {
        if solid {
            content
        } else {
            #if compiler(>=6.2)
            if #available(iOS 26.0, *) {
                content.glassEffect(.clear.interactive(), in: Capsule())
            } else {
                content.background(.ultraThinMaterial, in: Capsule())
            }
            #else
            content.background(.ultraThinMaterial, in: Capsule())
            #endif
        }
    }
}

private struct EclipseGlyph: View {
    let phase: EclipseMotion

    var body: some View {
        Canvas { context, size in
            let radius = size.width * (0.121 + 0.078 * (1 - phase.rays))
            let gold = Color(red: 1, green: 0.85, blue: 0.55)
            context.translateBy(x: size.width / 2, y: size.height / 2)
            let bounds = CGRect(x: -radius, y: -radius, width: 2 * radius, height: 2 * radius)
            let disc = Path(ellipseIn: bounds)
            if phase.rays > 0 {
                var rays = Path()
                for index in 0..<8 {
                    let angle = CGFloat(index) * .pi / 4
                    let start = radius + size.width * 0.057 * phase.rays
                    let end = start + size.width * 0.057 * phase.rays
                    rays.move(to: CGPoint(x: cos(angle) * start, y: sin(angle) * start))
                    rays.addLine(to: CGPoint(x: cos(angle) * end, y: sin(angle) * end))
                }
                let line = StrokeStyle(lineWidth: size.width * 0.035 * phase.rays, lineCap: .round)
                context.stroke(rays, with: .color(.black), style: line)
                context.stroke(rays, with: .color(gold.opacity(Double(phase.halo))), style: line)
            }
            if phase.halo > 0 {
                // Fade completely before the canvas edge, even at peak bloom.
                let reach = radius * 2.18
                let opacity = Double(phase.halo)
                let glow = Gradient(stops: [
                    .init(color: gold.opacity(0.82 * opacity), location: 0.45),
                    .init(color: gold.opacity(0.43 * opacity), location: 0.52),
                    .init(color: gold.opacity(0.16 * opacity), location: 0.64),
                    .init(color: gold.opacity(0.04 * opacity), location: 0.82),
                    .init(color: gold.opacity(0), location: 1)
                ])
                let area = CGRect(x: -reach, y: -reach, width: reach * 2, height: reach * 2)
                context.fill(Path(ellipseIn: area), with: .radialGradient(
                    glow, center: .zero, startRadius: 0, endRadius: reach))
                context.stroke(disc, with: .color(gold.opacity(opacity)), lineWidth: 1.55)
            }
            // Slide the dark occluder diagonally off the disc, leaving a true cutout.
            if phase.crescent < 1 {
                context.fill(disc, with: .color(.black.opacity(Double(1 - phase.crescent))))
            }
            if let arc = MoonArcs(radius: radius, fraction: phase.crescent) {
                // One silhouette and one antialiasing pass. Overlapping a disc
                // clip and an even-odd fill left a hairline across the cutout.
                var moon = Path()
                moon.addArc(center: .zero, radius: radius,
                            startAngle: .radians(arc.axis + arc.outerAngle),
                            endAngle: .radians(arc.axis - arc.outerAngle), clockwise: false)
                moon.addArc(center: CGPoint(x: arc.shift, y: -arc.shift), radius: arc.innerRadius,
                            startAngle: .radians(arc.axis - arc.innerAngle),
                            endAngle: .radians(arc.axis + arc.innerAngle), clockwise: true)
                moon.closeSubpath()
                context.fill(moon, with: .color(.white))
            }
            if phase.glint > 0 {
                // The diamond glides along the upper-right limb in either direction.
                let angle = -CGFloat.pi / 4 + (phase.progress - 0.5) * 2.8
                let distance = radius + 0.32
                let p = CGPoint(x: cos(angle) * distance, y: sin(angle) * distance)
                let intensity = Double(phase.glint)
                let flare = radius * 0.93
                let area = CGRect(x: p.x - flare, y: p.y - flare, width: 2 * flare, height: 2 * flare)
                context.fill(Path(ellipseIn: area), with: .radialGradient(
                    Gradient(colors: [.white.opacity(intensity), gold.opacity(0.36 * intensity), gold.opacity(0)]),
                    center: p, startRadius: 0, endRadius: flare
                ))
                context.translateBy(x: p.x, y: p.y)
                context.rotate(by: .radians(Double(angle)))
                let length = flare * phase.glint
                var star = Path()
                star.move(to: CGPoint(x: -length * 0.48, y: 0))
                for tip in [CGPoint(x: 0, y: -length * 0.45), CGPoint(x: length, y: 0),
                            CGPoint(x: 0, y: length * 0.45), CGPoint(x: -length * 0.48, y: 0)] {
                    star.addQuadCurve(to: tip, control: .zero)
                }
                context.fill(star, with: .color(.white.opacity(intensity)))
            }
        }
    }
}

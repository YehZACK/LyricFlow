import Foundation

/// Physical coordinates: sun on the left, moon on the right. No time-based work at rest.
struct EclipseMotion {
    let progress: CGFloat

    init(_ value: CGFloat) {
        progress = min(1, max(0, value))
    }

    static func isHorizontal(_ delta: CGSize) -> Bool {
        abs(delta.width) > abs(delta.height) * 1.2
    }

    static func dragged(from start: CGFloat, by delta: CGFloat, travel: CGFloat) -> CGFloat {
        EclipseMotion(start + delta / max(1, travel)).progress
    }

    static func settlesDark(_ position: CGFloat, projection: CGFloat) -> Bool {
        // A short flick can help near the midpoint, never jump the entire track.
        position + min(0.14, max(-0.14, projection)) >= 0.5
    }

    private func ease(_ from: CGFloat, _ to: CGFloat) -> CGFloat {
        let t = min(1, max(0, (progress - from) / (to - from)))
        return t * t * (3 - 2 * t)
    }

    var night: CGFloat { ease(0.14, 0.60) }
    var rays: CGFloat { 1 - ease(0.12, 0.44) }
    var halo: CGFloat { ease(0.13, 0.41) * (1 - ease(0.62, 0.85)) }
    var glint: CGFloat { ease(0.37, 0.50) * (1 - ease(0.50, 0.63)) }
    var crescent: CGFloat { ease(0.55, 0.93) }
    var leftHint: CGFloat { ease(0.70, 0.98) }
    var rightHint: CGFloat { 1 - ease(0.02, 0.30) }
}

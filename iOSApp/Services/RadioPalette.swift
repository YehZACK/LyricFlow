import Foundation

/// Opaque sRGB: no wallpaper or album art can change the contrast beneath a label.
struct RadioRGB: Equatable {
    let r: Double
    let g: Double
    let b: Double

    init(_ rgb: Int) {
        r = Double((rgb >> 16) & 255) / 255
        g = Double((rgb >> 8) & 255) / 255
        b = Double(rgb & 255) / 255
    }

    init(r: Double, g: Double, b: Double) {
        self.r = min(1, max(0, r))
        self.g = min(1, max(0, g))
        self.b = min(1, max(0, b))
    }

    var packed: Int {
        (Int((r * 255).rounded()) << 16) | (Int((g * 255).rounded()) << 8) | Int((b * 255).rounded())
    }

    func mixed(with other: Self, fraction t: Double) -> Self {
        Self(r: r + (other.r - r) * t, g: g + (other.g - g) * t, b: b + (other.b - b) * t)
    }

    var luminance: Double {
        func linear(_ x: Double) -> Double {
            x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }

    func contrast(with other: Self) -> Double {
        let first = luminance, second = other.luminance
        return (max(first, second) + 0.05) / (min(first, second) + 0.05)
    }

    var ink: Self { luminance > 0.179 ? Self(0) : Self(0xFFFFFF) }
}

struct RadioPalette {
    static let key = "auris.radio.rgb"
    static let original = 0x25161A
    let shell: RadioRGB
    let legend: RadioRGB
    let display: RadioRGB
    let keyTop: RadioRGB
    let keyBottom: RadioRGB
    let icon: RadioRGB
    let indicator: RadioRGB

    init(_ color: Int) {
        let paint = RadioRGB(color)
        shell = paint
        legend = paint.ink
        display = paint.mixed(with: RadioRGB(0x201D24), fraction: 0.77)
        let light = paint.ink == RadioRGB(0)
        let base = light ? 0x17151B : 0xFFFFFF
        let top = paint.mixed(with: RadioRGB(base), fraction: light ? 0.60 : 0.27)
        let bottom = paint.mixed(with: RadioRGB(base), fraction: light ? 0.76 : 0.12)
        let white = RadioRGB(0xFFFFFF)
        // Bound both ends of each monotonic gradient, including middle-gray paint.
        keyTop = top.contrast(with: white) >= 4.5 ? top : paint.mixed(with: RadioRGB(0), fraction: 0.25)
        keyBottom = bottom.contrast(with: white) >= 4.5 ? bottom : paint.mixed(with: RadioRGB(0), fraction: 0.36)
        icon = RadioRGB(0xFFFFFF)
        indicator = light ? RadioRGB(0x003621) : RadioRGB(0x78FFB3)
    }
}

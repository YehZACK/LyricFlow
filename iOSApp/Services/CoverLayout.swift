import Foundation

enum CoverStyle: String {
    static let storageKey = "lf_coverStyle"
    case automatic, immersive, classic
}

/// The system player often supplies only a square still. Inspect the border,
/// not the track title, to decide whether the background can be extended.
struct CoverLayout: Equatable, Sendable {
    struct RGB: Equatable, Sendable {
        let red, green, blue: Int
        func distance(to other: RGB) -> Int {
            max(abs(red - other.red), abs(green - other.green), abs(blue - other.blue))
        }
    }

    let ratio: CGFloat
    let edge: RGB?
    let portrait: Bool
    static let fallback = CoverLayout(ratio: 1, edge: nil, portrait: false)

    func resolved(_ preference: CoverStyle) -> CoverStyle {
        if preference != .automatic { return preference }
        return portrait || edge != nil ? .immersive : .classic
    }

    // Fit the whole artwork above the track title. Only background color extends
    // outside the frame, so letters near the edge never run under the camera.
    func fittedSize(in area: CGSize, style: CoverStyle) -> CGSize {
        let fraction: CGFloat
        if resolved(style) == .classic { fraction = 0.84 }
        else if portrait { fraction = 1 }
        else { fraction = edge == nil ? 0.96 : 0.74 }
        let width = max(0, min(area.width * fraction, area.height * ratio))
        return CGSize(width: width, height: width / ratio)
    }

    static func analyze(rgba: [UInt8], side: Int, imageSize: CGSize) -> CoverLayout {
        guard side >= 12, side <= 128, rgba.count == side * side * 4,
              imageSize.width > 0, imageSize.height > 0 else { return .fallback }
        let ratio = imageSize.width / imageSize.height
        let ordinary = CoverLayout(ratio: ratio, edge: nil, portrait: false)
        guard min(imageSize.width, imageSize.height) >= 160 else { return ordinary }
        if (0.55...0.89).contains(ratio) {
            return CoverLayout(ratio: ratio, edge: nil, portrait: true)
        }
        guard (0.94...1.06).contains(ratio) else { return ordinary }

        var sides = [RGB](), ends = [RGB](), interior = [RGB]()
        let band = max(1, side / 12)
        for y in 0..<side {
            for x in 0..<side {
                let i = (y * side + x) * 4
                guard rgba[i + 3] > 240 else { return ordinary }
                let sample = RGB(red: Int(rgba[i]), green: Int(rgba[i + 1]), blue: Int(rgba[i + 2]))
                if x < band || x >= side - band { sides.append(sample) }
                else if y < band || y >= side - band { ends.append(sample) }
                else { interior.append(sample) }
            }
        }

        let border = sides + ends
        func median(_ channel: KeyPath<RGB, Int>) -> Int {
            border.map { $0[keyPath: channel] }.sorted()[border.count / 2]
        }
        let paper = RGB(red: median(\.red), green: median(\.green), blue: median(\.blue))
        func coverage(_ samples: [RGB]) -> Double {
            let matches = samples.filter { $0.distance(to: paper) <= 40 }.count
            return Double(matches) / Double(samples.count)
        }
        // Require room on both axes and a distinct central subject. Busy edges,
        // letterboxing, flat placeholders and ambiguous images stay framed.
        guard coverage(sides) >= 0.78, coverage(ends) >= 0.52,
              coverage(interior) < 0.88 else { return ordinary }
        return CoverLayout(ratio: ratio, edge: paper, portrait: false)
    }
}

/// Preserve the drawing surface for square covers at both ends of the transition.
struct CoverTransition {
    let canvas: CGSize
    let scale: CGFloat
    let crop: Bool

    init(size: CGSize, thumbnail: CGFloat, showingLyrics: Bool) {
        let canScale = abs(size.width - size.height) < 0.5 && size.width > thumbnail && thumbnail > 0
        crop = showingLyrics && !canScale
        canvas = crop ? CGSize(width: thumbnail, height: thumbnail) : size
        scale = showingLyrics && canScale ? thumbnail / size.width : 1
    }
}

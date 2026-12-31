import Foundation

@main
enum CoverLayoutChecks {
    static func main() throws {
        let side = 36
        let size = CGSize(width: 800, height: 800)
        var image: [UInt8] = []
        for y in 0..<side {
            for x in 0..<side {
                let subject = (8..<28).contains(x) && (4..<32).contains(y)
                image += subject ? [24, 31, 35, 255] : [209, 195, 166, 255]
            }
        }
        let neutral = CoverLayout.analyze(rgba: image, side: side, imageSize: size)
        precondition(neutral.resolved(.automatic) == .immersive)
        precondition(neutral.resolved(.classic) == .classic)

        for y in 0..<side {
            for x in 0..<side where (x < 4 || x >= side - 4) && (y + x).isMultiple(of: 2) {
                image[(y * side + x) * 4] = 10
            }
        }
        let busy = CoverLayout.analyze(rgba: image, side: side, imageSize: size)
        let tall = CoverLayout.analyze(rgba: image, side: side, imageSize: CGSize(width: 600, height: 800))
        precondition(busy.resolved(.automatic) == .classic)
        precondition(busy.resolved(.immersive) == .immersive)
        precondition(tall.resolved(.automatic) == .immersive)
        precondition(CoverLayout.analyze(rgba: [], side: side, imageSize: .zero) == .fallback)

        for layout in [neutral, busy, tall, CoverLayout.fallback] {
            for area in [CGSize(width: 320, height: 180), CGSize(width: 390, height: 420),
                         CGSize(width: 430, height: 488), CGSize(width: 768, height: 598)] {
                for style in [CoverStyle.automatic, .immersive, .classic] {
                    let result = layout.fittedSize(in: area, style: style)
                    let large = CoverTransition(size: result, thumbnail: 70, showingLyrics: false)
                    let small = CoverTransition(size: result, thumbnail: 70, showingLyrics: true)
                    precondition(large.canvas == result && large.scale == 1 && !large.crop)
                    precondition(abs(small.canvas.width * small.scale - 70) < 0.001)
                    precondition(abs(small.canvas.height * small.scale - 70) < 0.5)
                    if result.width == result.height { precondition(small.canvas == large.canvas) }
                    if layout.portrait { precondition(small.crop) }
                    precondition(result.width > 0 && result.width <= area.width)
                    precondition(result.height > 0 && result.height <= area.height + 0.001)
                    precondition(abs(result.width / result.height - layout.ratio) < 0.001)
                }
            }
        }
        print("Cover layout checks passed")
    }
}

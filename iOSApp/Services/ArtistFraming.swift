import Foundation

/// Normalized input rectangles use top-left coordinates. If a full-width crop
/// would cut off a face, preserve the whole photo over a blurred background.
struct ArtistFraming {
    let frame: CGRect
    let needsBackdrop: Bool

    init(image: CGSize, canvas: CGSize, faces: CGRect?, circular: Bool = false) {
        guard image.width > 0, image.height > 0, canvas.width > 0, canvas.height > 0 else {
            frame = .zero
            needsBackdrop = false
            return
        }
        let fill = max(canvas.width / image.width, canvas.height / image.height)
        if circular {
            // Fit the bounding box diagonal inside the circular label. A group
            // near an edge can reveal a strip of the soft backdrop.
            let box = faces ?? CGRect(x: 0.5, y: 0.5, width: 0, height: 0)
            let diagonal = hypot(box.width * image.width, box.height * image.height)
            let limit = min(canvas.width, canvas.height) * 0.92
            let zoom = diagonal > 0 ? min(fill, limit / diagonal) : fill
            let w = image.width * zoom, h = image.height * zoom
            let dx = canvas.width / 2 - w * box.midX
            let dy = canvas.height / 2 - h * box.midY
            let centered = CGRect(x: dx, y: dy, width: w, height: h)
            frame = centered
            needsBackdrop = !centered.contains(CGRect(origin: .zero, size: canvas))
            return
        }
        let fit = min(canvas.width / image.width, canvas.height / image.height)
        let subject = faces ?? CGRect(x: 0.5, y: 0.39, width: 0, height: 0)
        let wide = subject.width * image.width * fill > canvas.width * 0.94
        let tall = subject.height * image.height * fill > canvas.height * 0.86
        let padded = wide || tall
        let scale = padded ? fit : fill
        let width = image.width * scale
        let height = image.height * scale
        let x = min(0, max(canvas.width - width, canvas.width / 2 - subject.midX * width))
        let y = min(0, max(canvas.height - height, canvas.height * 0.47 - subject.midY * height))
        frame = CGRect(x: padded ? (canvas.width - width) / 2 : x,
                       y: padded ? (canvas.height - height) / 2 : y,
                       width: width, height: height)
        needsBackdrop = padded
    }
}

/// Some social previews are already circular portraits on a pale or transparent
/// mat. Detect the repeated circular edge, not just the brightness of the photo.
enum VinylPortraitMat {
    static let side = 128

    /// Input is the central square in premultiplied RGBA. Return the fraction
    /// of the shorter side to keep, leaving the source asset untouched.
    static func fraction(_ pixels: [UInt8]) -> CGFloat? {
        guard pixels.count == side * side * 4 else { return nil }
        let half = side / 2
        func blank(_ x: Int, _ y: Int) -> Bool {
            let i = (y * side + x) * 4
            if pixels[i + 3] < 24 { return true }
            let r = pixels[i], g = pixels[i + 1], b = pixels[i + 2]
            let low = min(r, g, b)
            return low >= 226 && max(r, g, b) - low <= 16
        }
        var radii: [Int] = []
        for ray in 0..<48 {
            let angle = Double(ray) * .pi / 24
            let dx = cos(angle), dy = sin(angle)
            for radius in stride(from: half - 1, through: half / 3, by: -1) {
                let x = Int(Double(half) + dx * Double(radius))
                let y = Int(Double(half) + dy * Double(radius))
                if !blank(x, y) {
                    radii.append(radius)
                    break
                }
            }
        }
        guard radii.count >= 32 else { return nil }
        radii.sort()
        let edge = radii[radii.count / 2]
        guard (26...60).contains(edge),
              radii.filter({ abs($0 - edge) <= 2 }).count >= 28 else { return nil }
        // Inset just past the JPEG/antialiasing fringe.
        return CGFloat(edge - 1) / CGFloat(half)
    }
}

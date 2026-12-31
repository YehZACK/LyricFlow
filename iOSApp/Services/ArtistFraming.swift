import Foundation

/// Normalized input rectangles use top-left coordinates. If a full-width crop
/// would cut off a face, preserve the whole photo over a blurred background.
struct ArtistFraming {
    let frame: CGRect
    let needsBackdrop: Bool

    init(image: CGSize, canvas: CGSize, faces: CGRect?) {
        guard image.width > 0, image.height > 0, canvas.width > 0, canvas.height > 0 else {
            frame = .zero
            needsBackdrop = false
            return
        }
        let fill = max(canvas.width / image.width, canvas.height / image.height)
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

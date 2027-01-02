import Foundation

/// Top-left pixel coordinates in a tightly packed RGBA8 bitmap. Examine
/// contiguous outer rows/columns only, never holes or highlights inside the art.
enum VinylTrim {
    private struct Sample {
        let r, g, b, a: Int

        init(_ rgba: [UInt8], _ offset: Int) {
            r = Int(rgba[offset])
            g = Int(rgba[offset + 1])
            b = Int(rgba[offset + 2])
            a = Int(rgba[offset + 3])
        }

        var clear: Bool { a <= 10 }
        var white: Bool { !clear && min(r, g, b) >= 242 }

        func matches(_ reference: Sample) -> Bool {
            // A transparent PNG can have an additional baked-in white mat.
            if reference.clear || reference.white { return clear || white }
            return !clear && abs(a - reference.a) <= 18 && abs(r - reference.r) <= 18
                && abs(g - reference.g) <= 18 && abs(b - reference.b) <= 18
        }
    }

    static func contentBounds(_ rgba: [UInt8], width: Int, height: Int) -> CGRect? {
        guard width > 0, height > 0, width <= Int.max / 4 / height,
              rgba.count == width * height * 4 else { return nil }
        let full = CGRect(x: 0, y: 0, width: width, height: height)

        // Fix the reference for the entire sweep. Relearning it at each
        // step would eat a gradient or a solid block of the actual cover.
        func depth(origin: Int, step: Int, inward: Int, length: Int, limit: Int) -> Int {
            let samples = (0...8).map { Sample(rgba, (origin + $0 * (length - 1) / 8 * step) * 4) }
            let reference = samples.max { lhs, rhs in
                samples.filter { $0.matches(lhs) }.count < samples.filter { $0.matches(rhs) }.count
            }!
            let missesAllowed = length * 6 / 100
            for layer in 0..<limit {
                let base = origin + layer * inward
                var misses = 0
                for position in 0..<length {
                    let pixel = Sample(rgba, (base + position * step) * 4)
                    if !pixel.matches(reference) {
                        misses += 1
                        if misses > missesAllowed {
                            // A smooth colour ramp can have uniform rows too.
                            // Without a transition at the cut, keep the ramp.
                            if layer > 0, !reference.white, !reference.clear {
                                var transitions = 0
                                for index in 0..<length {
                                    let offset = base + index * step
                                    let inner = Sample(rgba, offset * 4)
                                    let outer = Sample(rgba, (offset - inward) * 4)
                                    if !inner.matches(outer) {
                                        transitions += 1
                                        if transitions > missesAllowed { return layer }
                                    }
                                }
                                return 0
                            }
                            return layer
                        }
                    }
                }
            }
            // A constant colour reaching the opposite side is not a border.
            return 0
        }

        var top = depth(origin: 0, step: 1, inward: width, length: width, limit: height)
        var bottom = depth(origin: (height - 1) * width, step: 1, inward: -width, length: width, limit: height)
        guard top + bottom < height else { return full }
        let rows = height - top - bottom
        let left = depth(origin: top * width, step: width, inward: 1, length: rows, limit: width)
        let right = depth(origin: top * width + width - 1, step: width, inward: -1, length: rows, limit: width)
        guard left + right < width else { return full }
        let columns = width - left - right
        // Side bars of another colour may have obscured the horizontal bars.
        if columns < width {
            if top == 0 { top = depth(origin: left, step: 1, inward: width, length: columns, limit: height) }
            if bottom == 0 {
                bottom = depth(origin: (height - 1) * width + left, step: 1, inward: -width, length: columns, limit: height)
            }
        }
        let remaining = height - top - bottom
        guard remaining > 0, Double(columns * remaining) >= 0.30 * Double(width * height) else { return full }
        return CGRect(x: left, y: top, width: columns, height: remaining)
    }

    /// The face detector reports normalized bounds in the original image.
    /// Position a square inside the valid region without scaling the subject
    /// down to fit the mask. Large groups still fill the disc edge to edge.
    static func square(in bounds: CGRect, imageSize: CGSize, portrait: Bool,
                       faces: CGRect? = nil) -> CGRect {
        let side = min(bounds.width, bounds.height)
        var x = bounds.midX - side * 0.5
        var y = bounds.minY + (bounds.height - side) * (portrait ? 0.37 : 0.5)
        if portrait, let faces, !faces.isEmpty, !faces.isInfinite, !faces.isNull {
            x = faces.midX * imageSize.width - side * 0.5
            y = faces.midY * imageSize.height - side * 0.45
        }
        return CGRect(x: max(bounds.minX, min(bounds.maxX - side, x.rounded())),
                      y: max(bounds.minY, min(bounds.maxY - side, y.rounded())),
                      width: side, height: side)
    }
}

#if canImport(UIKit)
import UIKit

/// Called only by the detached image workers. The original is kept for the
/// ordinary player, colours and sharing. NSCache evicts both keys and values.
enum VinylArtwork {
    private static let covers: NSCache<UIImage, UIImage> = {
        let cache = NSCache<UIImage, UIImage>()
        cache.totalCostLimit = 24 * 1024 * 1024
        cache.countLimit = 12
        return cache
    }()

    static func cover(_ source: UIImage) -> UIImage {
        if let cached = covers.object(forKey: source) { return cached }
        let bitmap: CGImage?
        if source.imageOrientation == .up, let cg = source.cgImage {
            bitmap = cg
        } else {
            let size = source.size
            guard size.width > 0, size.height > 0 else { return source }
            let format = UIGraphicsImageRendererFormat()
            format.scale = min(source.scale, 1400 / max(size.width, size.height))
            bitmap = UIGraphicsImageRenderer(size: size, format: format).image { _ in
                source.draw(in: CGRect(origin: .zero, size: size))
            }.cgImage
        }
        guard let bitmap, !Task.isCancelled else { return source }
        let result = square(bitmap, portrait: false)
        let image = UIImage(cgImage: result)
        covers.setObject(image, forKey: source, cost: bitmap.bytesPerRow * bitmap.height + result.bytesPerRow * result.height)
        return image
    }

    static func square(_ bitmap: CGImage, portrait: Bool, faces: CGRect? = nil) -> CGImage {
        let width = bitmap.width, height = bitmap.height
        guard width > 0, height > 0, width <= 4096, height <= 4096 else { return bitmap }
        let full = CGRect(x: 0, y: 0, width: width, height: height)
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        let success = rgba.withUnsafeMutableBytes { bytes -> Bool in
            let flags = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height,
                                          bitsPerComponent: 8, bytesPerRow: width * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: flags) else { return false }
            context.setBlendMode(.copy)
            context.draw(bitmap, in: full)
            return true
        }
        guard success, !Task.isCancelled,
              let bounds = VinylTrim.contentBounds(rgba, width: width, height: height) else { return bitmap }
        let rect = VinylTrim.square(in: bounds, imageSize: full.size, portrait: portrait, faces: faces)
        if rect == full { return bitmap }
        return bitmap.cropping(to: rect) ?? bitmap
    }
}
#endif

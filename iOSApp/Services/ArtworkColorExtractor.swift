import CoreGraphics
import CoreImage
import SwiftUI
import UIKit

public struct ArtworkPalette: Equatable, Sendable {
    public let primary: Color
    public let secondary: Color
    public let accent: Color
    public let base: Color

    public static let fallback = ArtworkPalette(
        primary: Color(red: 0.36, green: 0.16, blue: 0.22),
        secondary: Color(red: 0.18, green: 0.14, blue: 0.28),
        accent: Color(red: 0.26, green: 0.18, blue: 0.32),
        base: Color(red: 0.05, green: 0.05, blue: 0.07)
    )
}

/// Samples a downscaled album cover image to extract harmonious dark-mode MeshGradient colors
/// and pre-bakes a tiny blurred backdrop texture ONCE per song change for near-zero GPU/battery cost.
public enum ArtworkColorExtractor {
    private static let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    public static func extractPalette(from image: UIImage) -> ArtworkPalette {
        guard let cgImage = image.cgImage else { return .fallback }
        let sampleSize = 12
        let width = sampleSize
        let height = sampleSize
        let bytesPerPixel = 4
        let bytesPerRow = bytesPerPixel * width
        var pixels = [UInt8](repeating: 0, count: width * height * bytesPerPixel)

        guard let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return .fallback
        }

        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        var topR = 0.0, topG = 0.0, topB = 0.0, topCount = 0.0
        var botR = 0.0, botG = 0.0, botB = 0.0, botCount = 0.0
        var rightR = 0.0, rightG = 0.0, rightB = 0.0, rightCount = 0.0
        var bestSat = -1.0
        var accentR = 0.36, accentG = 0.16, accentB = 0.22

        for y in 0..<height {
            for x in 0..<width {
                let idx = (y * width + x) * bytesPerPixel
                let r = Double(pixels[idx]) / 255.0
                let g = Double(pixels[idx + 1]) / 255.0
                let b = Double(pixels[idx + 2]) / 255.0

                let maxC = max(r, g, b)
                let minC = min(r, g, b)
                let sat = maxC > 0 ? (maxC - minC) / maxC : 0
                let lum = 0.2126 * r + 0.7152 * g + 0.0722 * b

                if sat > bestSat && lum > 0.08 && lum < 0.85 {
                    bestSat = sat
                    accentR = r
                    accentG = g
                    accentB = b
                }

                if y < height / 2 {
                    topR += r; topG += g; topB += b; topCount += 1
                } else {
                    botR += r; botG += g; botB += b; botCount += 1
                }
                if x >= width / 2 {
                    rightR += r; rightG += g; rightB += b; rightCount += 1
                }
            }
        }

        let tR = topCount > 0 ? topR / topCount : 0.22
        let tG = topCount > 0 ? topG / topCount : 0.16
        let tB = topCount > 0 ? topB / topCount : 0.20

        let bR = botCount > 0 ? botR / botCount : 0.08
        let bG = botCount > 0 ? botG / botCount : 0.07
        let bB = botCount > 0 ? botB / botCount : 0.10

        let rR = rightCount > 0 ? rightR / rightCount : 0.26
        let rG = rightCount > 0 ? rightG / rightCount : 0.18
        let rB = rightCount > 0 ? rightB / rightCount : 0.28

        func darkened(_ r: Double, _ g: Double, _ b: Double, factor: Double) -> Color {
            Color(
                red: min(0.86, max(0.03, r * factor)),
                green: min(0.86, max(0.03, g * factor)),
                blue: min(0.86, max(0.04, b * factor))
            )
        }

        let primary = darkened(accentR, accentG, accentB, factor: 0.78)
        let secondary = darkened(tR, tG, tB, factor: 0.62)
        let accent = darkened(rR, rG, rB, factor: 0.68)
        let base = darkened(bR, bG, bB, factor: 0.32)
        return ArtworkPalette(primary: primary, secondary: secondary, accent: accent, base: base)
    }

    /// Pre-bakes a tiny 96x96 saturated + Gaussian-blurred texture ONCE on song change (~1.5ms).
    /// Eliminates 100% of expensive per-frame SwiftUI .blur() GPU passes during jelly animation.
    public static func makePreBlurredBackdrop(from image: UIImage) -> UIImage? {
        let thumbSize = CGSize(width: 96, height: 96)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: thumbSize, format: format)
        let small = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: thumbSize))
        }
        guard let ciInput = CIImage(image: small) else { return small }
        let extent = ciInput.extent

        var current = ciInput
        if let colorFilter = CIFilter(name: "CIColorControls") {
            colorFilter.setValue(current, forKey: kCIInputImageKey)
            colorFilter.setValue(1.55, forKey: kCIInputSaturationKey)
            colorFilter.setValue(1.06, forKey: kCIInputContrastKey)
            if let out = colorFilter.outputImage {
                current = out
            }
        }

        if let blurFilter = CIFilter(name: "CIGaussianBlur") {
            blurFilter.setValue(current.clampedToExtent(), forKey: kCIInputImageKey)
            blurFilter.setValue(12.0, forKey: kCIInputRadiusKey)
            if let out = blurFilter.outputImage?.cropped(to: extent) {
                current = out
            }
        }

        guard let cgOut = ciContext.createCGImage(current, from: extent) else { return small }
        return UIImage(cgImage: cgOut)
    }
}

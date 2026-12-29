import CoreGraphics
import SwiftUI
import UIKit

public struct ArtworkPalette: Equatable, Sendable {
    public let primary: Color
    public let secondary: Color
    public let base: Color

    public static let fallback = ArtworkPalette(
        primary: Color(red: 0.36, green: 0.16, blue: 0.18),
        secondary: Color(red: 0.18, green: 0.14, blue: 0.22),
        base: Color(red: 0.05, green: 0.05, blue: 0.06)
    )
}

/// Samples a downscaled album cover image to extract harmonious dark-mode background colors
/// (matching Apple Music / Fig 3 album-color adaptive mode).
public enum ArtworkColorExtractor {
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

        // Accumulate top-half, bottom-half, and most-saturated pixel
        var topR = 0.0, topG = 0.0, topB = 0.0, topCount = 0.0
        var botR = 0.0, botG = 0.0, botB = 0.0, botCount = 0.0
        var bestSat = -1.0
        var accentR = 0.36, accentG = 0.16, accentB = 0.18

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

                // Skip near-pure white/black pixels when picking dominant accent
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
            }
        }

        let tR = topCount > 0 ? topR / topCount : 0.2
        let tG = topCount > 0 ? topG / topCount : 0.15
        let tB = topCount > 0 ? topB / topCount : 0.18

        let bR = botCount > 0 ? botR / botCount : 0.08
        let bG = botCount > 0 ? botG / botCount : 0.07
        let bB = botCount > 0 ? botB / botCount : 0.09

        // Gently darken so white lyrics maintain crisp contrast on every album cover
        func darkened(_ r: Double, _ g: Double, _ b: Double, factor: Double) -> Color {
            Color(
                red: min(0.85, max(0.03, r * factor)),
                green: min(0.85, max(0.03, g * factor)),
                blue: min(0.85, max(0.04, b * factor))
            )
        }

        let primary = darkened(accentR, accentG, accentB, factor: 0.72)
        let secondary = darkened(tR, tG, tB, factor: 0.58)
        let base = darkened(bR, bG, bB, factor: 0.34)
        return ArtworkPalette(primary: primary, secondary: secondary, base: base)
    }
}

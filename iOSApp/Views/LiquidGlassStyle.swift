import SwiftUI

// MARK: - Unified Official iOS 26 Liquid Glass Helper
// Uses native .glassEffect(.regular.interactive(), in:) when compiled with Xcode 26+ (Swift 6.2+) on iOS 26+,
// and falls back seamlessly to a crisp specular frosted glass surface on Xcode 16 / iOS 17-25.
extension View {
    @ViewBuilder
    func lfLiquidGlass<S: InsettableShape>(in shape: S) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self
                .glassEffect(.regular.interactive(), in: shape)
        } else {
            lfFallbackGlass(in: shape)
        }
        #else
        lfFallbackGlass(in: shape)
        #endif
    }

    @ViewBuilder
    func lfGlassCard<S: InsettableShape>(in shape: S) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self
                .glassEffect(.regular, in: shape)
        } else {
            lfFallbackGlassCard(in: shape)
        }
        #else
        lfFallbackGlassCard(in: shape)
        #endif
    }

    private func lfFallbackGlass<S: InsettableShape>(in shape: S) -> some View {
        self
            .background(.ultraThinMaterial, in: shape)
            .overlay(
                shape.strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: .white.opacity(0.42), location: 0.0),
                            .init(color: .white.opacity(0.12), location: 0.45),
                            .init(color: .white.opacity(0.06), location: 0.72),
                            .init(color: .white.opacity(0.26), location: 1.0)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.85
                )
            )
            .shadow(color: .black.opacity(0.28), radius: 14, y: 6)
    }

    private func lfFallbackGlassCard<S: InsettableShape>(in shape: S) -> some View {
        self
            .background(
                shape.fill(LFDesign.surface.opacity(0.90))
            )
            .background(.ultraThinMaterial, in: shape)
            .overlay(
                shape.strokeBorder(
                    LinearGradient(
                        colors: [Color.primary.opacity(0.12), LFDesign.hairline, Color.primary.opacity(0.08)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.7
                )
            )
    }
}

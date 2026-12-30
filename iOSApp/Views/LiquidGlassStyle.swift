import SwiftUI

// MARK: - Unified Official iOS 26 Liquid Glass Helper
// Uses native iOS 26 Liquid Glass APIs (.glassEffect, .buttonStyle(.glass), .buttonStyle(.glassProminent),
// GlassEffectContainer) when compiled with Xcode 26+ (Swift 6.2+) on iOS 26+,
// and falls back seamlessly to crisp frosted glass on Xcode 16 / iOS 17-25.

/// Wraps sibling Liquid Glass elements in Apple's official iOS 26 `GlassEffectContainer`
/// so adjacent glass controls share unified optical refraction and morphing.
/// Note: Do NOT wrap `Menu` inside `LFGlassContainer` due to an iOS 26.1 morphing quirk.
struct LFGlassContainer<Content: View>: View {
    var spacing: CGFloat = 12
    @ViewBuilder var content: () -> Content

    var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
        #else
        content()
        #endif
    }
}

/// Tactile press-feedback style (press scales to 0.94, springs back cleanly with stiffness 300 / damping 26).
struct LFChipPressButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(!reduceMotion && configuration.isPressed ? 0.94 : 1.0)
            .animation(
                reduceMotion
                    ? .easeOut(duration: 0.1)
                    : .interpolatingSpring(stiffness: 300, damping: 26),
                value: configuration.isPressed
            )
    }
}

extension View {
    /// Interactive Liquid Glass surface for custom shapes (circles, pills, rounded badges).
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

    /// Non-interactive Liquid Glass surface for grouped cards and containers.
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

    /// Non-pressable informational badge (no drop shadow, 1px inner border, soft status tint).
    /// Visually distinguishes status tags from pressable Liquid Glass buttons.
    func lfInfoBadge(tint: Color = .secondary) -> some View {
        self
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(tint.opacity(0.12), in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(tint.opacity(0.22), lineWidth: 0.75)
            )
    }

    /// Official iOS 26 translucent Liquid Glass button (`.buttonStyle(.glass)`).
    /// Apply directly to a `Button` whose label does NOT already apply `.lfLiquidGlass`.
    @ViewBuilder
    func lfOfficialGlassButton(controlSize: ControlSize = .regular) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self
                .buttonStyle(.glass)
                .buttonBorderShape(.capsule)
                .controlSize(controlSize)
        } else {
            self
                .buttonStyle(.plain)
                .lfFallbackGlass(in: Capsule())
        }
        #else
        self
            .buttonStyle(.plain)
            .lfFallbackGlass(in: Capsule())
        #endif
    }

    /// Official iOS 26 prominent tinted Liquid Glass button (`.buttonStyle(.glassProminent)`).
    /// Apply directly to a primary CTA `Button` or `ShareLink`.
    @ViewBuilder
    func lfOfficialGlassProminentButton(tint: Color, controlSize: ControlSize = .regular) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.capsule)
                .controlSize(controlSize)
                .tint(tint)
        } else {
            self
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(controlSize)
                .tint(tint)
        }
        #else
        self
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .controlSize(controlSize)
            .tint(tint)
        #endif
    }

    private func lfFallbackGlass<S: InsettableShape>(in shape: S) -> some View {
        self
            .background(.ultraThinMaterial, in: shape)
            .overlay(
                shape.strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: .white.opacity(0.25), location: 0.0),
                            .init(color: .white.opacity(0.08), location: 0.45),
                            .init(color: .white.opacity(0.06), location: 0.72),
                            .init(color: .white.opacity(0.14), location: 1.0)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.6
                )
            )
            // Multi-layer micro-elevation: contact shadow + hairline edge + soft lift
            .shadow(color: .black.opacity(0.05), radius: 0.8, x: 0, y: 1)
            .shadow(color: .black.opacity(0.02), radius: 0.5, x: 0, y: 0)
            .shadow(color: .black.opacity(0.20), radius: 7, x: 0, y: 4)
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
                        colors: [Color.white.opacity(0.25), LFDesign.hairline, Color.primary.opacity(0.08)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.6
                )
            )
    }
}

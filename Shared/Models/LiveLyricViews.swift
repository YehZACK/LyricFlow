#if os(iOS)
import SwiftUI

struct LockLyricCard: View {
    let previous: String?
    let previousTranslation: String?
    let current: String
    let translation: String?
    let next: String?
    let fontSize: CGFloat
    let tint: Color?
    var compatibilityGlass = false

    var body: some View {
        let displayCurrent = current.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "等待同步歌詞…"
            : current

        VStack(spacing: 0) {
            secondary(previous, size: 12, opacity: 0.68, height: LockLyricLayout.previous)
            secondary(previousTranslation, size: 11, opacity: 0.56, height: LockLyricLayout.previousTranslation)
            Text(verbatim: displayCurrent)
                .font(.system(size: fontSize, weight: .bold))
                .foregroundStyle(Color.white)
                .lineLimit(2)
                .minimumScaleFactor(0.78)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .frame(height: LockLyricLayout.current, alignment: .center)
                .clipped()
            secondary(translation, size: 13, opacity: 0.94, height: LockLyricLayout.translation)
            secondary(next, size: 12, opacity: 0.66, height: LockLyricLayout.next)
        }
        .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
        .padding(.horizontal, 16)
        .padding(.vertical, LockLyricLayout.inset)
        .frame(maxWidth: .infinity)
        .frame(height: LockLyricLayout.height)
        .background {
            LockGlassBackground(tint: tint, compatibility: compatibilityGlass)
        }
        .transaction { $0.animation = nil }
    }

    private func secondary(_ value: String?, size: CGFloat, opacity: Double, height: CGFloat) -> some View {
        Text(verbatim: LockLyricLayout.singleLine(value))
            .font(.system(size: size, weight: .medium))
            .foregroundStyle(Color.white.opacity(opacity))
            .lineLimit(1)
            .minimumScaleFactor(0.82)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .clipped()
            .accessibilityHidden(value?.isEmpty ?? true)
    }
}

// Keep text outside the effect. A dark underlay survives non-rendering
// widget snapshots and stays legible against light wallpaper.
private struct LockGlassBackground: View {
    let tint: Color?
    let compatibility: Bool
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    private let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)

    var body: some View {
        if reduceTransparency {
            shape.fill(Color(white: 0.10))
        } else {
            #if compiler(>=6.2)
            if #available(iOS 26.0, *), !compatibility {
                shape.fill(Color.black.opacity(0.48))
                    .glassEffect(.regular.tint((tint ?? .black).opacity(0.20)), in: shape)
                    .overlay(shape.fill(Color.black.opacity(0.25)))
            } else {
                material
            }
            #else
            material
            #endif
        }
    }

    private var material: some View {
        ZStack {
            shape.fill(.ultraThinMaterial)
            shape.fill((tint ?? .black).opacity(0.28))
            shape.fill(Color.black.opacity(0.42))
        }
    }
}
#endif

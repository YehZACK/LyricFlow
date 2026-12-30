#if os(iOS)
import SwiftUI

struct IslandSegment: View {
    let text: String
    let layout: IslandMarquee
    let color: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Text(verbatim: text)
                .font(.system(size: layout.fontSize, weight: .semibold))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.78)
                .id(text)
                .transition(reduceMotion ? .opacity : .push(from: .trailing))
        }
        .frame(minWidth: 0, idealWidth: layout.width, maxWidth: layout.width, alignment: .leading)
        .clipped()
    }
}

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

        VStack(spacing: 4) {
            if let previous, !previous.isEmpty {
                Text(verbatim: previous)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(Color.white.opacity(0.68))
                    .lineLimit(1)
                if let previousTranslation, !previousTranslation.isEmpty {
                    Text(verbatim: previousTranslation)
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(Color.white.opacity(0.56))
                        .lineLimit(1)
                }
            }
            Text(verbatim: displayCurrent)
                .font(.system(size: fontSize, weight: .bold))
                .foregroundStyle(Color.white)
                .lineLimit(2)
                .minimumScaleFactor(0.80)
                .layoutPriority(2)
            if let translation, !translation.isEmpty {
                Text(verbatim: translation)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.92))
                    .lineLimit(1)
                    .layoutPriority(1)
            }
            if let next, !next.isEmpty {
                Text(verbatim: next)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(Color.white.opacity(0.66))
                    .lineLimit(1)
            }
        }
        .multilineTextAlignment(.center)
        .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background {
            LockGlassBackground(tint: tint, compatibility: compatibilityGlass)
        }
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

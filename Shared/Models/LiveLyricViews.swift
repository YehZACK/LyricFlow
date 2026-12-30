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
        .modifier(LyricGlass(tint: tint))
        .environment(\.colorScheme, .dark)
    }
}

/// Uses reliable translucent dark material so Lock Screen Live Activity lyrics
/// never render blank on iOS 26 (where glassEffect + clear tint can hide foreground text).
private struct LyricGlass: ViewModifier {
    let tint: Color?
    private let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)

    func body(content: Content) -> some View {
        content
            .background(
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    shape.fill((tint ?? .black).opacity(0.36))
                    shape.fill(Color.black.opacity(0.22))
                }
            )
            .overlay(shape.strokeBorder(Color.white.opacity(0.24), lineWidth: 0.75))
            .clipShape(shape)
    }
}
#endif

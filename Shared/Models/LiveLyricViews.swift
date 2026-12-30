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
                .minimumScaleFactor(0.75)
                .id(text)
                .transition(reduceMotion ? .opacity : .push(from: .trailing))
        }
        .frame(minWidth: 0, idealWidth: layout.width, maxWidth: layout.width)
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
        VStack(spacing: 3) {
            if let previous, !previous.isEmpty {
                Text(verbatim: previous)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.64))
                    .lineLimit(1)
                if let previousTranslation, !previousTranslation.isEmpty {
                    Text(verbatim: previousTranslation)
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.52))
                        .lineLimit(1)
                }
            }
            Text(verbatim: current)
                .font(.system(size: fontSize, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(2)
                .minimumScaleFactor(0.78)
                .layoutPriority(2)
                .id(current)
                .transition(.push(from: .bottom))
            if let translation, !translation.isEmpty {
                Text(verbatim: translation)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(1)
                    .layoutPriority(1)
            }
            if let next, !next.isEmpty {
                Text(verbatim: next)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.64))
                    .lineLimit(1)
            }
        }
        .multilineTextAlignment(.center)
        .shadow(color: .black.opacity(0.36), radius: 2, y: 1)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .modifier(LyricGlass(tint: tint))
    }
}

private struct LyricGlass: ViewModifier {
    let tint: Color?
    private let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)

    @ViewBuilder func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular.tint((tint ?? .black).opacity(0.14)), in: shape)
        } else {
            fallback(content)
        }
        #else
        fallback(content)
        #endif
    }

    private func fallback(_ content: Content) -> some View {
        content
            .background((tint ?? .black).opacity(0.12), in: shape)
            .background(.ultraThinMaterial, in: shape)
            .overlay(shape.strokeBorder(.white.opacity(0.22), lineWidth: 0.75))
            .environment(\.colorScheme, .dark)
    }
}
#endif

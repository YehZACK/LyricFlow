import ActivityKit
import SwiftUI
import WidgetKit

private struct MovingCaption: View {
    let text: String
    let horizontal: Bool
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.isLuminanceReduced) private var dim
    var body: some View {
        ZStack {
            Text(text).id(text)
                .transition(reduce || dim ? .identity : .asymmetric(
                    insertion: .move(edge: horizontal ? .trailing : .bottom).combined(with: .opacity),
                    removal: .move(edge: horizontal ? .leading : .top).combined(with: .opacity)))
        }
        .animation(reduce || dim ? nil : .easeInOut(duration: horizontal ? 0.25 : 0.36), value: text)
        .clipped()
    }
}

private struct LiveVerse: View {
    let state: AurisLyrics.ContentState
    let stale: Bool
    @Environment(\.accessibilityReduceTransparency) private var opaque
    var body: some View {
        VStack(spacing: 4) {
            MovingCaption(text: stale ? state.title : state.line, horizontal: false)
                .font(.system(size: 21, weight: .bold))
                .lineLimit(2).minimumScaleFactor(0.68)
            if stale {
                Text("點一下回到 App 重新同步").font(.footnote)
            } else if !state.playing {
                Text("已暫停").font(.footnote)
            } else if let translation = state.translation, !translation.isEmpty {
                Text(translation).font(.system(size: 14, weight: .medium))
                    .lineLimit(2).minimumScaleFactor(0.8).opacity(0.86)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity).frame(height: 104)
        .padding(.horizontal, 16)
        .foregroundStyle(.white)
        .background {
            if opaque {
                Color(white: 0.08)
            } else {
                #if compiler(>=6.2)
                if #available(iOS 26.0, *) {
                    Color.black.opacity(0.42).glassEffect(.regular.tint(.black.opacity(0.28)), in: RoundedRectangle(cornerRadius: 25))
                } else {
                    Color.black.opacity(0.48).background(.ultraThinMaterial)
                }
                #else
                Color.black.opacity(0.48).background(.ultraThinMaterial)
                #endif
            }
        }
    }
}

struct LyricLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AurisLyrics.self) { context in
            LiveVerse(state: context.state, stale: context.isStale)
                .activityBackgroundTint(.clear)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) {
                    LiveVerse(state: context.state, stale: context.isStale)
                }
            } compactLeading: {
                compact(context.isStale ? String(context.state.title.prefix(5)) : context.state.left)
            } compactTrailing: {
                compact(context.isStale ? "" : context.state.right)
            } minimal: {
                Text(String((context.isStale ? context.state.title : context.state.left).prefix(2)))
                    .font(.caption2.bold()).lineLimit(1).minimumScaleFactor(0.7)
            }
        }
    }

    private func compact(_ value: String) -> some View {
        MovingCaption(text: value, horizontal: true)
            .font(.system(size: 12, weight: .semibold)).lineLimit(1)
            .minimumScaleFactor(0.72).frame(maxWidth: 67)
    }
}

import ActivityKit
import SwiftUI
import UIKit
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

private struct IslandMarqueeStrip: View {
    let text: String
    let lineID: Int
    let progress: Double
    let stepSeconds: Double
    let playing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.isLuminanceReduced) private var dim

    private let windowWidth: CGFloat = 76

    var body: some View {
        let contentWidth = IslandMarquee.estimatedWidth(of: text)
        let overflow = max(0, contentWidth - windowWidth + 10)
        let clamped = min(1, max(0, progress))
        let offset = (reduce || dim || overflow <= 0) ? 0 : -overflow * clamped

        ZStack(alignment: .leading) {
            Text(text)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .offset(x: offset)
                .animation(
                    reduce || dim || !playing ? nil : .linear(duration: max(0.16, stepSeconds)),
                    value: offset
                )
                .id(lineID)
                .transition(reduce || dim ? .identity : .opacity)
        }
        .frame(width: windowWidth, height: 18, alignment: .leading)
        .clipped()
        .mask {
            if overflow > 0 {
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: .white, location: 0.10),
                        .init(color: .white, location: 0.90),
                        .init(color: .clear, location: 1.0)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            } else {
                Rectangle()
            }
        }
        .animation(reduce || dim ? nil : .easeInOut(duration: 0.18), value: lineID)
    }
}

private struct IslandArtworkThumb: View {
    let revision: Int
    let size: CGFloat

    var body: some View {
        Group {
            if let data = SharedStore.readLiveArtwork(), let uiImage = UIImage(data: data) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    Color.white.opacity(0.14)
                    Image(systemName: "music.note")
                        .font(.system(size: size * 0.52, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
        .id(revision)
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
                IslandMarqueeStrip(
                    text: context.isStale ? context.state.title : context.state.line,
                    lineID: context.isStale ? -999 : context.state.index,
                    progress: context.isStale ? 0 : context.state.progress,
                    stepSeconds: context.state.stepSeconds,
                    playing: context.state.playing
                )
            } compactTrailing: {
                IslandArtworkThumb(revision: context.state.artworkRev, size: 18)
            } minimal: {
                IslandArtworkThumb(revision: context.state.artworkRev, size: 16)
            }
        }
    }
}

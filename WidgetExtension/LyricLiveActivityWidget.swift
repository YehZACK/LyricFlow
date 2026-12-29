import ActivityKit
import SwiftUI
import WidgetKit

struct LyricLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        let baseConfig = ActivityConfiguration(for: LyricActivityAttributes.self) { context in
            // Minimalist translucent frosted-glass 3-line bilingual layout (no redundant header or progress bar)
            ZStack(alignment: .bottomTrailing) {
                VStack(spacing: 8) {
                    // Previous line (faded)
                    if let prev = context.state.previousLine, !prev.isEmpty {
                        VStack(spacing: 2) {
                            Text(prev)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.white.opacity(0.45))
                                .lineLimit(1)
                            if let prevTrans = context.state.previousTranslatedLine, !prevTrans.isEmpty {
                                Text(prevTrans)
                                    .font(.system(size: 11, weight: .regular))
                                    .foregroundStyle(.white.opacity(0.35))
                                    .lineLimit(1)
                            }
                        }
                    }

                    // Active line (centered, crisp, highlighted)
                    VStack(spacing: 3) {
                        Text(context.state.currentLine)
                            .font(.system(size: 19, weight: .bold))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.72)
                        if let trans = context.state.translatedLine, !trans.isEmpty {
                            Text(trans)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(.white.opacity(0.88))
                                .multilineTextAlignment(.center)
                                .lineLimit(1)
                        }
                    }
                    .padding(.vertical, 2)

                    // Next line (faded)
                    if let next = context.state.nextLine, !next.isEmpty {
                        VStack(spacing: 2) {
                            Text(next)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.white.opacity(0.45))
                                .lineLimit(1)
                            if let nextTrans = context.state.nextTranslatedLine, !nextTrans.isEmpty {
                                Text(nextTrans)
                                    .font(.system(size: 11, weight: .regular))
                                    .foregroundStyle(.white.opacity(0.35))
                                    .lineLimit(1)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20)
                .padding(.vertical, 16)

                // Subtle bottom-right refresh indicator
                Image(systemName: context.state.isPlaying ? "arrow.clockwise" : "pause.fill")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.45))
                    .padding(10)
            }
            .activityBackgroundTint(.clear)
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: "music.note")
                        .foregroundStyle(.white.opacity(0.85))
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(context.state.isPlaying ? "播放中" : "已暫停")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.state.trackTitle)
                        .font(.caption.bold())
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 4) {
                        Text(context.state.currentLine)
                            .font(.subheadline.bold())
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                        if let trans = context.state.translatedLine, !trans.isEmpty {
                            Text(trans)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
            } compactLeading: {
                Image(systemName: "music.note")
                    .foregroundStyle(.white)
            } compactTrailing: {
                Text(context.state.currentLine)
                    .font(.caption2.bold())
                    .lineLimit(1)
                    .frame(maxWidth: 115)
            } minimal: {
                Image(systemName: "music.note")
                    .foregroundStyle(.white)
            }
        }

        if #available(iOS 18.0, *) {
            return baseConfig.supplementalActivityFamilies([.small])
        } else {
            return baseConfig
        }
    }
}

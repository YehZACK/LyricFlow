import ActivityKit
import SwiftUI
import WidgetKit

struct LyricLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        let baseConfig = ActivityConfiguration(for: LyricActivityAttributes.self) { context in
            // Fixed-height translucent glass 3-line bilingual layout (zero height jitter on wrap/line change)
            ZStack(alignment: .bottomTrailing) {
                VStack(spacing: 6) {
                    // Previous line slot (fixed single-line slot)
                    Text(context.state.previousLine ?? " ")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(context.state.previousLine == nil ? 0 : 0.45))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(height: 18)

                    // Active line slot (strictly fixed height, auto-scales smoothly if long text wraps)
                    VStack(spacing: 2) {
                        Text(context.state.currentLine)
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.72)

                        if let trans = context.state.translatedLine, !trans.isEmpty {
                            Text(trans)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.white.opacity(0.86))
                                .multilineTextAlignment(.center)
                                .lineLimit(1)
                                .minimumScaleFactor(0.78)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 52, alignment: .center)

                    // Next line slot (fixed single-line slot)
                    Text(context.state.nextLine ?? " ")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(context.state.nextLine == nil ? 0 : 0.45))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(height: 18)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .frame(height: 124)

                // Subtle bottom-right refresh indicator
                Image(systemName: context.state.isPlaying ? "arrow.clockwise" : "pause.fill")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.45))
                    .padding(10)
            }
            .frame(maxWidth: .infinity, minHeight: 124, maxHeight: 124)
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
                            .minimumScaleFactor(0.75)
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

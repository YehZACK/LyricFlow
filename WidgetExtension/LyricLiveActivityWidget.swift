import ActivityKit
import SwiftUI
import WidgetKit

struct LyricLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LyricActivityAttributes.self) { context in
            // Lock Screen & iOS 26 CarPlay Dashboard high-contrast layout
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: context.state.isPlaying ? "waveform" : "pause.fill")
                        .foregroundStyle(.pink)
                    Text("\(context.state.trackTitle) — \(context.state.artist)")
                        .font(.caption.bold())
                        .lineLimit(1)
                    Spacer()
                }
                .foregroundStyle(.white.opacity(0.8))

                Text(context.state.currentLine)
                    .font(.headline.bold())
                    .foregroundStyle(.white)
                    .lineLimit(2)

                if let trans = context.state.translatedLine, !trans.isEmpty {
                    Text(trans)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.82))
                        .lineLimit(1)
                }

                ProgressView(value: context.state.progress)
                    .tint(.pink)
            }
            .padding()
            .activityBackgroundTint(Color(red: 0.09, green: 0.10, blue: 0.18))
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: "music.note")
                        .foregroundStyle(.pink)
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
                    .foregroundStyle(.pink)
            } compactTrailing: {
                Text(context.state.currentLine)
                    .font(.caption2.bold())
                    .lineLimit(1)
                    .frame(maxWidth: 110)
            } minimal: {
                Image(systemName: "music.note")
                    .foregroundStyle(.pink)
            }
        }
        .supplementalActivityFamilies([.small])
    }
}

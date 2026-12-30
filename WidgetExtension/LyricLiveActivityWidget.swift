import AppIntents
import ActivityKit
import SwiftUI
import WidgetKit

struct LyricLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LyricActivityAttributes.self) { context in
            let state = context.state.displayed(isStale: context.isStale)
            Button(intent: SyncLockLyricsIntent()) {
                LockLyricCard(
                    lineIndex: state.lineIndex,
                    current: state.currentLine,
                    translation: state.showLockTranslation ? state.translatedLine : nil,
                    fontSize: LockLyricLayout.fontSize(state.islandFontSize),
                    tint: state.useArtworkColor ? colorFromHex(state.tintHex) : nil,
                    compatibilityGlass: state.compatibilityGlass == true
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("點兩下重新同步歌詞")
            .activityBackgroundTint(Color.black.opacity(0.01))
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { _ in
            // ActivityConfiguration requires an island. Leave every region empty,
            // including when a pre-upgrade activity carries old island settings.
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) { EmptyView() }
            } compactLeading: {
                EmptyView()
            } compactTrailing: {
                EmptyView()
            } minimal: {
                EmptyView()
            }
            .contentMargins(.all, 0, for: .compactLeading)
            .contentMargins(.all, 0, for: .compactTrailing)
            .contentMargins(.all, 0, for: .minimal)
            .contentMargins(.all, 0, for: .expanded)
        }
    }

    private func colorFromHex(_ hex: String?) -> Color? {
        guard let hex else { return nil }
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let val = UInt64(s, radix: 16) else { return nil }
        let r = Double((val >> 16) & 0xFF) / 255.0
        let g = Double((val >> 8) & 0xFF) / 255.0
        let b = Double(val & 0xFF) / 255.0
        return Color(red: r, green: g, blue: b)
    }
}

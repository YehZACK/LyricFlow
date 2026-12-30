import ActivityKit
import SwiftUI
import WidgetKit

struct LyricLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LyricActivityAttributes.self) { context in
            let state = context.state.displayed(isStale: context.isStale)
            LockLyricCard(
                previous: state.previousLine,
                previousTranslation: state.showLockTranslation ? state.previousTranslatedLine : nil,
                current: state.currentLine,
                translation: state.showLockTranslation ? state.translatedLine : nil,
                next: state.nextLine,
                fontSize: lockFontSize(state.islandFontSize),
                tint: state.useArtworkColor ? colorFromHex(state.tintHex) : nil,
                compatibilityGlass: state.compatibilityGlass == true
            )
            .activityBackgroundTint(Color.black.opacity(0.01))
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let state = context.state.displayed(isStale: context.isStale)
            let textColor: Color = state.useArtworkColor ? (colorFromHex(state.tintHex) ?? .white) : .white
            let layout = IslandMarquee(text: state.currentLine, widthMode: state.islandWidthMode,
                                        fontMode: state.islandFontSize)
            let page = layout.page(state.marqueeStep ?? 0)

            return DynamicIsland {
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 4) {
                        Text(state.currentLine)
                            .font(.system(size: expandedFontSize(state.islandFontSize), weight: .bold))
                            .foregroundStyle(textColor)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.82)

                        if state.showIslandTranslation, let tr = state.translatedLine, !tr.isEmpty {
                            Text(tr)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.white.opacity(0.82))
                                .multilineTextAlignment(.center)
                                .lineLimit(1)
                        }

                        if let next = state.nextLine, !next.isEmpty {
                            Text(next)
                                .font(.system(size: 11, weight: .regular))
                                .foregroundStyle(.white.opacity(0.45))
                                .lineLimit(1)
                        }
                    }
                    .padding(.horizontal, 8)
                }
            } compactLeading: {
                if state.hideDynamicIsland == true {
                    EmptyView()
                } else {
                    IslandSegment(text: page.leading, layout: layout, color: textColor)
                        .accessibilityLabel(Text(verbatim: state.currentLine))
                }
            } compactTrailing: {
                if state.hideDynamicIsland == true {
                    EmptyView()
                } else if layout.wide && !page.trailing.isEmpty {
                    IslandSegment(text: page.trailing, layout: layout, color: textColor)
                        .accessibilityHidden(true)
                } else {
                    EmptyView()
                }
            } minimal: {
                if state.hideDynamicIsland == true {
                    EmptyView()
                } else {
                    Text(verbatim: String(page.leading.prefix(2)))
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(textColor)
                        .accessibilityLabel(Text(verbatim: state.currentLine))
                }
            }
        }
    }

    private func expandedFontSize(_ mode: String) -> CGFloat {
        switch mode {
        case "small": return 14
        case "large": return 19
        default: return 16
        }
    }

    private func lockFontSize(_ mode: String) -> CGFloat {
        switch mode {
        case "small": return 15
        case "large": return 20
        default: return 17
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

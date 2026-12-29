import ActivityKit
import SwiftUI
import WidgetKit

struct LyricLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LyricActivityAttributes.self) { context in
            // Lock Screen Banner (gradient card, pure lyrics, no album art)
            let state = context.state
            let accent = colorFromHex(state.tintHex)
            ZStack {
                if let accent, state.useArtworkColor {
                    LinearGradient(
                        colors: [accent.opacity(0.68), accent.opacity(0.28), Color(red: 0.09, green: 0.09, blue: 0.12)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                } else {
                    LinearGradient(
                        colors: [Color(red: 0.16, green: 0.16, blue: 0.19), Color(red: 0.08, green: 0.08, blue: 0.10)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }

                VStack(spacing: 3) {
                    if let prev = state.previousLine, !prev.isEmpty {
                        Text(prev)
                            .font(.system(size: 12, weight: .regular))
                            .foregroundStyle(.white.opacity(0.45))
                            .lineLimit(1)
                    }
                    if state.showLockTranslation, let prevTr = state.previousTranslatedLine, !prevTr.isEmpty {
                        Text(prevTr)
                            .font(.system(size: 11, weight: .regular))
                            .foregroundStyle(.white.opacity(0.35))
                            .lineLimit(1)
                    }

                    Text(state.currentLine)
                        .font(.system(size: lockFontSize(state.islandFontSize), weight: .bold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                        .padding(.top, 2)

                    if state.showLockTranslation, let tr = state.translatedLine, !tr.isEmpty {
                        Text(tr)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.white.opacity(0.86))
                            .multilineTextAlignment(.center)
                            .lineLimit(1)
                    }

                    if let next = state.nextLine, !next.isEmpty {
                        Text(next)
                            .font(.system(size: 12, weight: .regular))
                            .foregroundStyle(.white.opacity(0.45))
                            .lineLimit(1)
                            .padding(.top, 2)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
            }
            .activityBackgroundTint(.black)
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let state = context.state
            let accent = colorFromHex(state.tintHex)
            let textColor: Color = (state.useArtworkColor && accent != nil) ? accent!.opacity(0.95) : .white
            let compactFont = compactFontSize(state.islandFontSize)
            let maxWidth: CGFloat = (state.islandWidthMode == "max") ? 190 : 118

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
                DynamicIslandExpandedRegion(.bottom) {
                    EmptyView()
                }
            } compactLeading: {
                // Pure text-only lyric pill (NO album artwork!)
                Text(state.currentLine)
                    .font(.system(size: compactFont, weight: .semibold))
                    .foregroundStyle(textColor)
                    .lineLimit(1)
                    .frame(maxWidth: maxWidth, alignment: .leading)
                    .padding(.leading, 4)
            } compactTrailing: {
                if state.isPlaying {
                    Circle()
                        .fill(textColor.opacity(0.75))
                        .frame(width: 5, height: 5)
                        .padding(.trailing, 4)
                } else {
                    Text("暫停")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.white.opacity(0.55))
                        .padding(.trailing, 4)
                }
            } minimal: {
                // Minimal text glyph only (no album art)
                Image(systemName: "text.quote")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(textColor)
            }
        }
    }

    private func compactFontSize(_ mode: String) -> CGFloat {
        switch mode {
        case "small": return 11
        case "large": return 14
        default: return 12.5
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

import AppKit
import SwiftUI

/// Native macOS floating lyrics bar using NSPanel (stays on top across all Spaces without stealing focus).
@MainActor
public final class MacFloatingPanelController {
    private var panel: NSPanel?

    public func show(monitor: MacMusicMonitor) {
        if let panel {
            panel.orderFront(nil)
            return
        }

        let contentView = MacFloatingLyricsContentView(monitor: monitor)
        let hosting = NSHostingView(rootView: contentView)

        let newPanel = NSPanel(
            contentRect: NSRect(x: 300, y: 120, width: 560, height: 78),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        newPanel.isFloatingPanel = true
        newPanel.level = .floating
        newPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        newPanel.isOpaque = false
        newPanel.backgroundColor = .clear
        newPanel.isMovableByWindowBackground = true
        newPanel.contentView = hosting
        newPanel.orderFront(nil)
        panel = newPanel
    }

    public func hide() {
        panel?.orderOut(nil)
    }
}

struct MacFloatingLyricsContentView: View {
    var monitor: MacMusicMonitor

    var body: some View {
        VStack(spacing: 4) {
            Text(monitor.currentLine)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
            Text("\(monitor.currentTitle) — \(monitor.currentArtist)")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.75))
                .lineLimit(1)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.black.opacity(0.76))
        )
    }
}

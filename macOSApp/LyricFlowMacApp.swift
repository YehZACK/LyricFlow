import SwiftUI

@main
struct LyricFlowMacApp: App {
    @State private var monitor = MacMusicMonitor()
    private let panelController = MacFloatingPanelController()

    var body: some Scene {
        MenuBarExtra(monitor.currentTitle, systemImage: "music.note") {
            VStack(alignment: .leading, spacing: 8) {
                Text(monitor.currentTitle).font(.headline)
                Text(monitor.currentArtist).font(.caption).foregroundStyle(.secondary)
                Divider()
                if monitor.permissionBlocked {
                    Button("授權讀取 Apple Music（僅需一次）") {
                        monitor.requestPermissionOnce()
                    }
                }
                Button("顯示桌面懸浮歌詞條") {
                    panelController.show(monitor: monitor)
                }
                Button("隱藏懸浮歌詞條") {
                    panelController.hide()
                }
                Divider()
                Button("結束") {
                    NSApplication.shared.terminate(nil)
                }
            }
            .padding(8)
        }
        .onChange(of: monitor.permissionBlocked) { _, _ in }

        Settings {
            VStack(spacing: 12) {
                Text("LyricsFlowZ（macOS）").font(.title3.bold())
                Button("開始偵測播放狀態") { monitor.start() }
                Button("開啟桌面懸浮條") { panelController.show(monitor: monitor) }
            }
            .padding(24)
            .frame(width: 340)
            .onAppear { monitor.start() }
        }
    }
}

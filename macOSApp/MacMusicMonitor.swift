import AppKit
import Carbon
import Foundation

/// Safe macOS Music / Spotify monitor that checks AEDeterminePermissionToAutomateTarget first
/// to eliminate the repeated macOS permission popup bug found in other lyrics apps.
@MainActor
@Observable
public final class MacMusicMonitor {
    public var currentTitle: String = "等待播放音樂"
    public var currentArtist: String = ""
    public var currentLine: String = "在 Apple Music 或 Spotify 播放音樂即可顯示桌面歌詞"
    public var permissionBlocked: Bool = false

    private var timer: Timer?

    public func start() {
        stop()
        timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.pollAppleMusicSafely() }
        }
        pollAppleMusicSafely()
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// Pre-checks Apple Events permission without spamming system alerts.
    private func hasAutomationPermission(bundleID: String) -> Bool {
        let targetDesc = NSAppleEventDescriptor(bundleIdentifier: bundleID)
        let status = AEDeterminePermissionToAutomateTarget(
            targetDesc.aeDesc,
            typeWildCard,
            typeWildCard,
            false // false = never spam popup during background polling
        )
        return status == noErr
    }

    public func requestPermissionOnce() {
        let targetDesc = NSAppleEventDescriptor(bundleIdentifier: "com.apple.Music")
        let status = AEDeterminePermissionToAutomateTarget(
            targetDesc.aeDesc,
            typeWildCard,
            typeWildCard,
            true
        )
        permissionBlocked = (status != noErr)
    }

    private func pollAppleMusicSafely() {
        let bundleID = "com.apple.Music"
        guard hasAutomationPermission(bundleID: bundleID) else {
            permissionBlocked = true
            return
        }
        permissionBlocked = false

        let scriptSource = """
        if application "Music" is running then
            tell application "Music"
                if player state is playing then
                    return (name of current track) & "||" & (artist of current track)
                end if
            end tell
        end if
        return ""
        """
        var errorDict: NSDictionary?
        if let script = NSAppleScript(source: scriptSource),
           let output = script.executeAndReturnError(&errorDict).stringValue,
           !output.isEmpty {
            let parts = output.components(separatedBy: "||")
            if parts.count == 2 {
                currentTitle = parts[0]
                currentArtist = parts[1]
            }
        }
    }
}

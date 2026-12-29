import ActivityKit
import Foundation

/// Manages Dynamic Island, Lock Screen, and CarPlay Live Activities with smart deduplication.
@MainActor
public final class LiveActivityManager {
    private var currentActivity: Activity<LyricActivityAttributes>?
    private var lastState: LyricActivityAttributes.ContentState?
    public var onPushTokenReceived: ((String) -> Void)?

    public var isRunning: Bool {
        if let currentActivity, currentActivity.activityState == .active {
            return true
        }
        return false
    }

    public func start(sourceName: String, initialState: LyricActivityAttributes.ContentState) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        for existing in Activity<LyricActivityAttributes>.activities {
            if existing.id != currentActivity?.id {
                Task { await existing.end(nil, dismissalPolicy: .immediate) }
            }
        }

        if isRunning {
            Task { await update(state: initialState, force: true) }
            return
        }

        let attributes = LyricActivityAttributes(sourceName: sourceName)
        let content = ActivityContent(state: initialState, staleDate: Date().addingTimeInterval(3600))
        do {
            let activity = try Activity.request(
                attributes: attributes,
                content: content,
                pushType: .token
            )
            currentActivity = activity
            lastState = initialState
            observePushToken(for: activity)
        } catch {
            if let activity = try? Activity.request(attributes: attributes, content: content, pushType: nil) {
                currentActivity = activity
                lastState = initialState
            }
        }
    }

    public func update(state: LyricActivityAttributes.ContentState, force: Bool = false) async {
        guard let activity = currentActivity, activity.activityState == .active else { return }
        if !force, let prev = lastState, isVisuallyIdentical(prev, state) {
            return
        }
        lastState = state
        let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(3600))
        await activity.update(content)
    }

    public func stop() async {
        lastState = nil
        for activity in Activity<LyricActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        currentActivity = nil
    }

    private func isVisuallyIdentical(
        _ a: LyricActivityAttributes.ContentState,
        _ b: LyricActivityAttributes.ContentState
    ) -> Bool {
        a.trackTitle == b.trackTitle &&
        a.artist == b.artist &&
        a.previousLine == b.previousLine &&
        a.currentLine == b.currentLine &&
        a.translatedLine == b.translatedLine &&
        a.nextLine == b.nextLine &&
        a.isPlaying == b.isPlaying &&
        a.islandWidthMode == b.islandWidthMode &&
        a.islandFontSize == b.islandFontSize &&
        a.useArtworkColor == b.useArtworkColor &&
        a.showIslandTranslation == b.showIslandTranslation &&
        a.showLockTranslation == b.showLockTranslation &&
        a.tintHex == b.tintHex
    }

    private func observePushToken(for activity: Activity<LyricActivityAttributes>) {
        Task { [weak self] in
            for await tokenData in activity.pushTokenUpdates {
                let hex = tokenData.map { String(format: "%02x", $0) }.joined()
                self?.onPushTokenReceived?(hex)
            }
        }
    }
}

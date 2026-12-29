import ActivityKit
import Foundation

/// Manages Dynamic Island, Lock Screen, and CarPlay Live Activities with update deduplication.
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

        // Clean up any ended or stale leftover activities from prior launches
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
        if !force, lastState == state { return }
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

    private func observePushToken(for activity: Activity<LyricActivityAttributes>) {
        Task { [weak self] in
            for await tokenData in activity.pushTokenUpdates {
                let hex = tokenData.map { String(format: "%02x", $0) }.joined()
                self?.onPushTokenReceived?(hex)
            }
        }
    }
}

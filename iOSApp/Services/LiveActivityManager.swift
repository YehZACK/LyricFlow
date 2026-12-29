import ActivityKit
import Foundation

/// Manages Dynamic Island, Lock Screen, and iOS 26 CarPlay Live Activities.
@MainActor
public final class LiveActivityManager {
    private var currentActivity: Activity<LyricActivityAttributes>?
    public var onPushTokenReceived: ((String) -> Void)?

    public var isRunning: Bool { currentActivity != nil }

    public func start(sourceName: String, initialState: LyricActivityAttributes.ContentState) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        if currentActivity != nil {
            Task { await update(state: initialState) }
            return
        }

        let attributes = LyricActivityAttributes(sourceName: sourceName)
        let content = ActivityContent(state: initialState, staleDate: Date().addingTimeInterval(120))
        do {
            let activity = try Activity.request(
                attributes: attributes,
                content: content,
                pushType: .token
            )
            currentActivity = activity
            observePushToken(for: activity)
        } catch {
            // Fallback without push token if APNs entitlement is not yet configured in local dev
            if let activity = try? Activity.request(attributes: attributes, content: content, pushType: nil) {
                currentActivity = activity
            }
        }
    }

    public func update(state: LyricActivityAttributes.ContentState) async {
        guard let activity = currentActivity else { return }
        let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(120))
        await activity.update(content)
    }

    public func stop() async {
        guard let activity = currentActivity else { return }
        await activity.end(nil, dismissalPolicy: .immediate)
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

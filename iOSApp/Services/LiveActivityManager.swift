import ActivityKit
import Foundation

@MainActor
public final class LiveActivityManager {
    private typealias LyricsActivity = Activity<LyricActivityAttributes>
    private typealias State = LyricActivityAttributes.ContentState
    private var activity: LyricsActivity?
    private var lastState: State?
    private var pending: State?
    private var writer: Task<Void, Never>?

    public var isRunning: Bool {
        guard let activity else { return false }
        return activity.activityState == .active || activity.activityState == .stale
    }

    public init() {
        // Reattach after iOS terminates the process while playback continues.
        activity = LyricsActivity.activities.first {
            $0.activityState == .active || $0.activityState == .stale
        }
        for other in LyricsActivity.activities where other.id != activity?.id {
            Task { await other.end(nil, dismissalPolicy: .immediate) }
        }
    }

    public func start(sourceName: String, initialState: LyricActivityAttributes.ContentState) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        if isRunning {
            update(state: initialState)
            return
        }
        writer?.cancel()
        writer = nil
        pending = nil
        let attributes = LyricActivityAttributes(sourceName: sourceName)
        // No push server is configured. Local updates do not require an APNs token.
        activity = try? LyricsActivity.request(attributes: attributes,
                                              content: content(initialState), pushType: nil)
        lastState = activity == nil ? nil : initialState
    }

    private func content(_ state: State) -> ActivityContent<State> {
        // One timed fallback at the next lyric boundary if the app is suspended.
        ActivityContent(state: state, staleDate: state.nextLineDate, relevanceScore: 0)
    }

    public func update(state: LyricActivityAttributes.ContentState) {
        guard let activity, isRunning else { return }
        if var old = lastState {
            old.progress = state.progress
            if let before = old.nextLineDate, let after = state.nextLineDate,
               abs(before.timeIntervalSince(after)) < 0.20 {
                old.nextLineDate = after
            }
            if old == state && activity.activityState != .stale { return }
        }
        lastState = state
        pending = state
        // Keep one writer and coalesce superseded seeks/settings while awaiting ActivityKit.
        guard writer == nil else { return }
        writer = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled, self.activity?.id == activity.id, let next = self.pending {
                self.pending = nil
                await activity.update(self.content(next))
            }
            if self.activity?.id == activity.id { self.writer = nil }
        }
    }

    public func flush() async {
        await writer?.value
    }

    public func stop() {
        writer?.cancel()
        writer = nil
        pending = nil
        lastState = nil
        let previous = activity
        activity = nil
        if let previous {
            Task { await previous.end(nil, dismissalPolicy: .immediate) }
        }
    }
}

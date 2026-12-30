import ActivityKit

// Upgrade cleanup only. Decode the old activity identity without retaining lyrics.
struct LyricActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {}
    var sourceName: String

    static func endPreviousSessions() async {
        for activity in Activity<Self>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}

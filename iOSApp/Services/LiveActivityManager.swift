import ActivityKit
import UIKit

@MainActor
final class LiveActivityManager {
    typealias Session = Activity<AurisLyrics>
    private var session: Session?
    private var last: AurisLyrics.ContentState?
    private var deadline: Date?
    private var cached: (line: UUID, end: Double, marquee: IslandMarquee)?
    private var retryAfter = Date.distantPast
    private var nextCheck = Date.distantPast
    private var initialized = false
    private var lastUpdate = Date.distantPast
    private var writer: Task<Void, Never>?
    private var pendingEnd: Task<Void, Never>?

    func reset() { retryAfter = .distantPast; nextCheck = .distantPast }

    private func finish() {
        pendingEnd?.cancel()
        pendingEnd = nil
        guard let current = session else { return }
        session = nil
        last = nil
        let previous = writer
        previous?.cancel()
        writer = nil
        Task {
            await previous?.value
            await current.end(nil, dismissalPolicy: .immediate)
        }
    }

    func sync(enabled: Bool, song: PlaybackSnapshot?, doc: LyricsDocument?, index: Int?,
              position: Double, translate: Bool, artworkRev: Int = 0, now: Date) -> String {
        if !initialized {
            initialized = true
            let existing = Session.activities
            session = existing.first
            for extra in existing.dropFirst() { Task { await extra.end(nil, dismissalPolicy: .immediate) } }
        }
        guard enabled else { finish(); return "" }
        guard now >= nextCheck else { return "" }
        nextCheck = now.addingTimeInterval(0.14)
        guard let song, !(song.isPlaying && song.duration > 0 && now.timeIntervalSince(song.trackStartDate) >= song.duration) else {
            if session != nil && pendingEnd == nil {
                pendingEnd = Task { [weak self] in
                    do { try await Task.sleep(for: .seconds(3)) } catch { return }
                    self?.finish()
                }
            }
            return "播放歌曲後自動顯示"
        }
        pendingEnd?.cancel()
        pendingEnd = nil
        if let current = session, current.activityState == .dismissed || current.activityState == .ended {
            session = nil
            last = nil
            retryAfter = .distantFuture
            return "即時動態已結束，重新開啟開關即可恢復"
        }
        if session == nil {
            guard now >= retryAfter else { return "" }
            guard UIApplication.shared.applicationState == .active else { return "回到 App 即可開始同步" }
            guard ActivityAuthorizationInfo().areActivitiesEnabled else {
                retryAfter = now.addingTimeInterval(10)
                return "請在 iOS 設定中允許 AurisMUSIC 即時動態"
            }
        }
        let title = String(song.title.prefix(64))
        var line = title
        var translation: String?
        var left = String(title.prefix(5))
        var right = String(song.artist.prefix(5))
        var remaining = song.duration > 0 ? song.duration - now.timeIntervalSince(song.trackStartDate) : 30
        var cue = -1
        var lineProgress = 0.0
        if let doc, doc.isSynced, !doc.isInstrumental, let index, doc.lines.indices.contains(index) {
            let item = doc.lines[index]
            let next = index + 1 < doc.lines.count ? doc.lines[index + 1].startTime : song.duration
            let end = next > item.startTime ? next : max(item.endTime, item.startTime + 4)
            if !item.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                if cached?.line != item.id || cached?.end != end {
                    cached = (item.id, end, IslandMarquee(item, until: end))
                }
                cue = index
                line = String(item.text.prefix(180))
                if translate { translation = item.translatedText.map { String($0.prefix(100)) } }
                if let marquee = cached?.marquee {
                    if let page = marquee.page(at: position) {
                        left = page.left
                        right = page.right
                    }
                    lineProgress = marquee.progress(at: position)
                }
                remaining = min(remaining, end - position)
            }
        } else if let first = doc?.lines.first, first.startTime > position {
            remaining = min(remaining, first.startTime - position)
        }
        let quantizedProgress = (lineProgress * 100).rounded() / 100
        let stepSeconds = 0.24
        let state = AurisLyrics.ContentState(
            title: title,
            line: line,
            translation: translation,
            left: left,
            right: right,
            playing: song.isPlaying,
            index: cue,
            progress: quantizedProgress,
            stepSeconds: stepSeconds,
            artworkRev: artworkRev
        )
        let expiry = song.isPlaying ? now.addingTimeInterval(max(1, remaining + 0.5)) : nil
        if let last, session != nil {
            let drift = abs((expiry ?? .distantFuture).timeIntervalSince(deadline ?? .distantFuture))
            let sameLine = last.title == state.title && last.index == cue && last.playing == state.playing && last.artworkRev == state.artworkRev
            let progressDelta = abs(state.progress - last.progress)
            if sameLine && progressDelta < 0.02 && drift < 0.6 { return "" }
            if sameLine && now.timeIntervalSince(lastUpdate) < 0.22 { return "" }
        }
        guard let bytes = try? JSONEncoder().encode(state), bytes.count < 3900 else { return "歌詞過長，已略過" }
        let content = ActivityContent(state: state, staleDate: expiry)
        if let current = session {
            let previous = writer
            previous?.cancel()
            writer = Task {
                await previous?.value
                guard !Task.isCancelled else { return }
                await current.update(content)
            }
        } else {
            do {
                session = try Session.request(attributes: AurisLyrics(), content: content, pushType: nil)
            } catch {
                retryAfter = now.addingTimeInterval(20)
                return "無法啟動即時動態，請檢查系統權限"
            }
        }
        last = state
        deadline = expiry
        lastUpdate = now
        return "已啟用，切歌時沿用同一個即時動態"
    }
}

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

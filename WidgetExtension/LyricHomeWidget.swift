import SwiftUI
import WidgetKit

struct LyricTimelineEntry: TimelineEntry {
    let date: Date
    let trackTitle: String
    let artist: String
    let currentLine: String
    let translatedLine: String?
    let nextLine: String?
    let isPlaying: Bool
}

struct LyricTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> LyricTimelineEntry {
        LyricTimelineEntry(
            date: Date(),
            trackTitle: "靈動歌詞",
            artist: "等待播放音樂",
            currentLine: "即時同步歌詞與繁中翻譯",
            translatedLine: "Synced lyrics & translations",
            nextLine: "支援桌面小工具、待機模式與 CarPlay",
            isPlaying: false
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (LyricTimelineEntry) -> Void) {
        completion(placeholder(in: context))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LyricTimelineEntry>) -> Void) {
        let now = Date()
        guard let snapshot = SharedStore.loadSnapshot(),
              let doc = SharedStore.loadLyrics(),
              !doc.lines.isEmpty else {
            let idle = placeholder(in: context)
            completion(Timeline(entries: [idle], policy: .after(now.addingTimeInterval(300))))
            return
        }

        let offsetMs = SharedStore.loadTotalOffsetMs()
        let showTrans = SharedStore.loadShowTranslation()
        let currentPos = snapshot.currentPosition(at: now, offsetMs: offsetMs)

        if !snapshot.isPlaying {
            let engine = SyncClockEngine()
            let idx = engine.activeLineIndex(in: doc, snapshot: snapshot, trackOffsetMs: offsetMs, at: now) ?? 0
            let line = doc.lines[idx]
            let entry = LyricTimelineEntry(
                date: now,
                trackTitle: snapshot.title,
                artist: snapshot.artist,
                currentLine: line.text,
                translatedLine: showTrans ? line.translatedText : nil,
                nextLine: doc.lines.indices.contains(idx + 1) ? doc.lines[idx + 1].text : nil,
                isPlaying: false
            )
            completion(Timeline(entries: [entry], policy: .after(now.addingTimeInterval(600))))
            return
        }

        var entries: [LyricTimelineEntry] = []
        let upcoming = doc.lines.enumerated().filter { $0.element.endTime >= currentPos }.prefix(35)

        for (idx, line) in upcoming {
            let delta = max(0, line.startTime - currentPos)
            let entryDate = now.addingTimeInterval(delta)
            entries.append(LyricTimelineEntry(
                date: entryDate,
                trackTitle: snapshot.title,
                artist: snapshot.artist,
                currentLine: line.text,
                translatedLine: showTrans ? line.translatedText : nil,
                nextLine: doc.lines.indices.contains(idx + 1) ? doc.lines[idx + 1].text : nil,
                isPlaying: true
            ))
        }

        if entries.isEmpty {
            entries.append(placeholder(in: context))
        }

        let reloadDate = now.addingTimeInterval(max(15, snapshot.duration - currentPos + 1.0))
        completion(Timeline(entries: entries, policy: .after(reloadDate)))
    }
}

struct LyricHomeWidgetView: View {
    var entry: LyricTimelineEntry
    @Environment(\.widgetFamily) var family

    private let warmAccent = Color(red: 0.86, green: 0.43, blue: 0.23)

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Circle()
                    .fill(entry.isPlaying ? warmAccent : Color.white.opacity(0.35))
                    .frame(width: 6, height: 6)
                Text(entry.trackTitle)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.65))
                    .lineLimit(1)
                Spacer()
            }

            Spacer(minLength: 2)

            Text(entry.currentLine)
                .font(.system(size: family == .systemSmall ? 14 : 17, weight: .medium))
                .foregroundStyle(.white)
                .lineLimit(2)

            if let trans = entry.translatedLine, !trans.isEmpty {
                Text(trans)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(1)
            }

            if family != .systemSmall, let next = entry.nextLine {
                Text(next)
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(.white.opacity(0.38))
                    .lineLimit(1)
            }
        }
        .padding(16)
        .containerBackground(for: .widget) {
            Color(red: 0.085, green: 0.085, blue: 0.095)
        }
    }
}

struct LyricHomeWidget: Widget {
    let kind: String = "LyricHomeWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: LyricTimelineProvider()) { entry in
            LyricHomeWidgetView(entry: entry)
        }
        .configurationDisplayName("靈動歌詞小工具")
        .description("極簡雙語即時同步歌詞小工具。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
    }
}

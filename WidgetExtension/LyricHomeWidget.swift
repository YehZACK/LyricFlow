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

/// Pre-schedules upcoming lyric lines as WidgetKit timeline entries so widgets stay synced without background hacks.
struct LyricTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> LyricTimelineEntry {
        LyricTimelineEntry(
            date: Date(),
            trackTitle: "靈動歌詞 Pro",
            artist: "等待播放音樂",
            currentLine: "即時同步歌詞與外文翻譯",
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

        // Pre-schedule up to 35 upcoming lyric lines for smooth automatic switching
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

        // Schedule reload right around expected track end to catch next song
        let reloadDate = now.addingTimeInterval(max(15, snapshot.duration - currentPos + 1.0))
        completion(Timeline(entries: entries, policy: .after(reloadDate)))
    }
}

struct LyricHomeWidgetView: View {
    var entry: LyricTimelineEntry
    @Environment(\.widgetFamily) var family

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: entry.isPlaying ? "record.circle.fill" : "music.note")
                    .foregroundStyle(.pink)
                Text(entry.trackTitle)
                    .font(.caption.bold())
                    .lineLimit(1)
                Spacer()
            }
            .foregroundStyle(.white.opacity(0.85))

            Spacer(minLength: 2)

            Text(entry.currentLine)
                .font(family == .systemSmall ? .subheadline.bold() : .headline.bold())
                .foregroundStyle(.white)
                .lineLimit(2)

            if let trans = entry.translatedLine, !trans.isEmpty {
                Text(trans)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.8))
                    .lineLimit(1)
            }

            if family != .systemSmall, let next = entry.nextLine {
                Text(next)
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.45))
                    .lineLimit(1)
            }
        }
        .padding(14)
        .containerBackground(for: .widget) {
            LinearGradient(
                colors: [Color(red: 0.11, green: 0.12, blue: 0.22), Color(red: 0.05, green: 0.06, blue: 0.11)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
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
        .description("在主畫面、待機模式與 CarPlay 顯示即時同步歌詞與翻譯。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
    }
}

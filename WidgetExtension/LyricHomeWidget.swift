import SwiftUI
import UIKit
import WidgetKit

struct LyricTimelineEntry: TimelineEntry {
    let date: Date
    let trackTitle: String
    let artist: String
    let previousLine: String?
    let currentLine: String
    let translatedLine: String?
    let nextLine: String?
    let nextLine2: String?
    let isPlaying: Bool
    let artworkData: Data?
}

struct LyricTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> LyricTimelineEntry {
        LyricTimelineEntry(
            date: Date(),
            trackTitle: "LyricsFlowZ",
            artist: "等待播放音樂",
            previousLine: nil,
            currentLine: "即時同步歌詞與繁中翻譯",
            translatedLine: "Synced lyrics & translations",
            nextLine: "播放音樂後將自動更新桌面小工具",
            nextLine2: nil,
            isPlaying: false,
            artworkData: nil
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (LyricTimelineEntry) -> Void) {
        let art = SharedStore.loadArtworkData()
        if let snapshot = SharedStore.loadSnapshot(),
           let doc = SharedStore.loadLyrics(),
           !doc.lines.isEmpty {
            let now = Date()
            let offsetMs = SharedStore.loadTotalOffsetMs()
            let showTrans = SharedStore.loadShowTranslation()
            let idx = SyncClockEngine().activeLineIndex(in: doc, snapshot: snapshot, trackOffsetMs: offsetMs, at: now) ?? 0
            let line = doc.lines[idx]
            completion(LyricTimelineEntry(
                date: now,
                trackTitle: snapshot.title,
                artist: snapshot.artist,
                previousLine: doc.lines.indices.contains(idx - 1) ? doc.lines[idx - 1].text : nil,
                currentLine: line.text,
                translatedLine: showTrans ? line.translatedText : nil,
                nextLine: doc.lines.indices.contains(idx + 1) ? doc.lines[idx + 1].text : nil,
                nextLine2: doc.lines.indices.contains(idx + 2) ? doc.lines[idx + 2].text : nil,
                isPlaying: snapshot.isPlaying,
                artworkData: art
            ))
            return
        }
        completion(placeholder(in: context))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LyricTimelineEntry>) -> Void) {
        let now = Date()
        let art = SharedStore.loadArtworkData()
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
            let idx = SyncClockEngine().activeLineIndex(in: doc, snapshot: snapshot, trackOffsetMs: offsetMs, at: now) ?? 0
            let line = doc.lines[idx]
            let entry = LyricTimelineEntry(
                date: now,
                trackTitle: snapshot.title,
                artist: snapshot.artist,
                previousLine: doc.lines.indices.contains(idx - 1) ? doc.lines[idx - 1].text : nil,
                currentLine: line.text,
                translatedLine: showTrans ? line.translatedText : nil,
                nextLine: doc.lines.indices.contains(idx + 1) ? doc.lines[idx + 1].text : nil,
                nextLine2: doc.lines.indices.contains(idx + 2) ? doc.lines[idx + 2].text : nil,
                isPlaying: false,
                artworkData: art
            )
            completion(Timeline(entries: [entry], policy: .after(now.addingTimeInterval(600))))
            return
        }

        var entries: [LyricTimelineEntry] = []
        let upcoming = doc.lines.enumerated().filter { $0.element.endTime >= currentPos }.prefix(40)

        for (idx, line) in upcoming {
            let delta = max(0, line.startTime - currentPos)
            let entryDate = now.addingTimeInterval(delta)
            entries.append(LyricTimelineEntry(
                date: entryDate,
                trackTitle: snapshot.title,
                artist: snapshot.artist,
                previousLine: doc.lines.indices.contains(idx - 1) ? doc.lines[idx - 1].text : nil,
                currentLine: line.text,
                translatedLine: showTrans ? line.translatedText : nil,
                nextLine: doc.lines.indices.contains(idx + 1) ? doc.lines[idx + 1].text : nil,
                nextLine2: doc.lines.indices.contains(idx + 2) ? doc.lines[idx + 2].text : nil,
                isPlaying: true,
                artworkData: art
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

    private let warmAccent = Color(red: 0.92, green: 0.45, blue: 0.24)

    private var artworkUIImage: UIImage? {
        guard let data = entry.artworkData else { return nil }
        return UIImage(data: data)
    }

    var body: some View {
        Group {
            switch family {
            case .accessoryRectangular:
                lockScreenView
            case .systemSmall:
                smallView
            case .systemLarge:
                largeView
            default:
                mediumView
            }
        }
        .containerBackground(for: .widget) {
            ZStack {
                Color(red: 0.08, green: 0.08, blue: 0.095)
                if let ui = artworkUIImage, family != .accessoryRectangular {
                    Image(uiImage: ui)
                        .resizable()
                        .scaledToFill()
                        .blur(radius: 26)
                        .opacity(0.45)
                    Color.black.opacity(0.38)
                }
            }
        }
    }

    private var lockScreenView: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(entry.currentLine)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
            if let trans = entry.translatedLine, !trans.isEmpty {
                Text(trans)
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            } else if let next = entry.nextLine {
                Text(next)
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                artworkThumb(size: 26, radius: 6)
                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.trackTitle)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))
                        .lineLimit(1)
                    Text(entry.artist)
                        .font(.system(size: 9, weight: .regular))
                        .foregroundStyle(.white.opacity(0.55))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }

            Spacer(minLength: 4)

            Text(entry.currentLine)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(3)
                .minimumScaleFactor(0.82)

            if let trans = entry.translatedLine, !trans.isEmpty {
                Text(trans)
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(.white.opacity(0.76))
                    .lineLimit(1)
            }
        }
        .padding(14)
    }

    private var mediumView: some View {
        HStack(spacing: 14) {
            artworkThumb(size: 88, radius: 14)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(entry.isPlaying ? warmAccent : Color.white.opacity(0.35))
                        .frame(width: 6, height: 6)
                    Text("\(entry.trackTitle) · \(entry.artist)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.68))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }

                Spacer(minLength: 2)

                Text(entry.currentLine)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)

                if let trans = entry.translatedLine, !trans.isEmpty {
                    Text(trans)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.78))
                        .lineLimit(1)
                }

                if let next = entry.nextLine {
                    Text(next)
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(.white.opacity(0.42))
                        .lineLimit(1)
                }
            }
        }
        .padding(16)
    }

    private var largeView: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                artworkThumb(size: 52, radius: 11)
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.trackTitle)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    HStack(spacing: 5) {
                        Circle()
                            .fill(entry.isPlaying ? warmAccent : Color.white.opacity(0.35))
                            .frame(width: 6, height: 6)
                        Text(entry.artist)
                            .font(.system(size: 13, weight: .regular))
                            .foregroundStyle(.white.opacity(0.68))
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }

            Spacer(minLength: 6)

            if let prev = entry.previousLine {
                Text(prev)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.white.opacity(0.35))
                    .lineLimit(1)
            }

            Text(entry.currentLine)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(3)
                .minimumScaleFactor(0.82)

            if let trans = entry.translatedLine, !trans.isEmpty {
                Text(trans)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.white.opacity(0.80))
                    .lineLimit(2)
            }

            if let next = entry.nextLine {
                Text(next)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.white.opacity(0.42))
                    .lineLimit(1)
                    .padding(.top, 2)
            }

            if let next2 = entry.nextLine2 {
                Text(next2)
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(.white.opacity(0.28))
                    .lineLimit(1)
            }

            Spacer(minLength: 4)
        }
        .padding(18)
    }

    @ViewBuilder
    private func artworkThumb(size: CGFloat, radius: CGFloat) -> some View {
        if let ui = artworkUIImage {
            Image(uiImage: ui)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Color.white.opacity(0.12))
                Image(systemName: "music.note")
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.65))
            }
            .frame(width: size, height: size)
        }
    }
}

struct LyricHomeWidget: Widget {
    let kind: String = "LyricHomeWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: LyricTimelineProvider()) { entry in
            LyricHomeWidgetView(entry: entry)
        }
        .configurationDisplayName("LyricsFlowZ 小工具")
        .description("在桌面即時顯示專輯封面、雙語同步歌詞與下一句預覽。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
    }
}

import AppIntents
import SwiftUI
import UIKit
import WidgetKit

struct LyricTimelineEntry: TimelineEntry {
    let date: Date
    let title: String
    let artist: String
    let playing: Bool
    let artwork: UIImage?
    let line: String
    let translation: String?
    let identity: String
    let symbol: String
    var canSwitch = false
    var coverOnly = false

    static func message(_ line: String, detail: String, symbol: String = "music.note") -> Self {
        Self(date: Date(), title: "AurisMUSIC", artist: detail, playing: false,
             artwork: nil, line: line, translation: nil, identity: line, symbol: symbol)
    }
}

struct LyricTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> LyricTimelineEntry {
        .message("讓歌詞跟著音樂向上滑動", detail: "同步歌詞")
    }

    func getSnapshot(in context: Context, completion: @escaping (LyricTimelineEntry) -> Void) {
        if context.isPreview { completion(placeholder(in: context)); return }
        completion(build(acknowledge: false).entries[0])
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LyricTimelineEntry>) -> Void) {
        let result = build(acknowledge: true)
        completion(Timeline(entries: result.entries, policy: result.policy))
    }

    private func build(acknowledge: Bool) -> (entries: [LyricTimelineEntry], policy: TimelineReloadPolicy) {
        guard SharedStore.container != nil else {
            return (entries: [.message("請檢查 App Groups 簽署", detail: "無法共享資料", symbol: "exclamationmark.triangle")], policy: .never)
        }
        guard let state = SharedStore.read() else {
            return (entries: [.message("開啟 App 開始同步", detail: "尚未收到資料")], policy: .after(Date().addingTimeInterval(300)))
        }
        if acknowledge { SharedStore.acknowledge(state.revision) }
        guard let song = state.snapshot else {
            return (entries: [.message("播放音樂後顯示歌詞", detail: "等待播放")], policy: .never)
        }
        let coverOnly = SharedStore.sharedDefaults.bool(forKey: ToggleLyricsIntent.key)
        let plan = state.schedule(at: Date(), coverOnly: coverOnly)
        let art = state.artwork.flatMap { UIImage(data: $0) }
        let entries = plan.frames.map { frame -> LyricTimelineEntry in
            let text: String
            var translation: String?
            var playing = song.isPlaying
            var symbol = playing ? "waveform" : "pause.fill"
            switch frame.slide {
            case .line(let index):
                text = state.cues[index].text
                translation = state.cues[index].translation
            case .intro: text = "前奏"
            case .cover: text = song.title; symbol = "music.note"
            case .ended, .idle:
                text = "開啟 App 重新同步"
                playing = false
                symbol = "arrow.clockwise"
            }
            let isCover = frame.slide == .cover
            return LyricTimelineEntry(date: frame.date, title: isCover ? song.artist : song.title,
                artist: isCover ? song.album : song.artist, playing: playing, artwork: art,
                line: text, translation: translation,
                identity: "\(song.trackID)|\(song.title)|\(frame.slide)|\(text)", symbol: symbol,
                canSwitch: !state.cues.isEmpty && frame.slide != .ended, coverOnly: coverOnly)
        }
        let policy: TimelineReloadPolicy = plan.reload.map { .after($0) } ?? .never
        return (entries: entries, policy: policy)
    }
}

struct LyricHomeWidgetView: View {
    let entry: LyricTimelineEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.isLuminanceReduced) private var dimmed

    private var large: Bool { family == .systemLarge }
    private var small: Bool { family == .systemSmall }
    private var fullColor: Bool { renderingMode == .fullColor }
    private var ink: Color { fullColor ? .white : .primary }

    var body: some View {
        VStack(alignment: .leading, spacing: large ? 18 : 8) {
            HStack(spacing: small ? 7 : 10) {
                if entry.canSwitch {
                    Button(intent: ToggleLyricsIntent()) { tile }
                        .buttonStyle(.plain)
                        .accessibilityLabel(entry.coverOnly ? "顯示歌詞" : "顯示專輯資訊")
                } else { tile }
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.title)
                        .font(.system(size: large ? 17 : (small ? 12 : 14), weight: .semibold))
                    if !entry.artist.isEmpty {
                        Text(entry.artist)
                            .font(.system(size: large ? 14 : 11, weight: .medium))
                            .foregroundStyle(ink.opacity(0.75))
                    }
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                if !small { status }
            }
            .fixedSize(horizontal: false, vertical: true)
            ZStack(alignment: .leading) {
                verse
                    .id(entry.identity)
                    .transition(reduceMotion || dimmed ? .identity : .asymmetric(
                        insertion: .move(edge: .bottom).combined(with: .opacity),
                        removal: .move(edge: .top).combined(with: .opacity)))
            }
            .animation(reduceMotion || dimmed ? nil : .easeInOut(duration: 0.38), value: entry.identity)
            .clipped()
        }
        .foregroundStyle(ink)
        .containerBackground(for: .widget) {
            ZStack {
                Color(white: 0.09)
                if let image = entry.artwork, fullColor && !opaque && !dimmed {
                    Image(uiImage: image).resizable().scaledToFill().blur(radius: 22)
                        .overlay(LinearGradient(colors: [.black.opacity(0.59), .black.opacity(0.72)],
                                                startPoint: .topLeading, endPoint: .bottomTrailing))
                }
            }
        }
    }

    private var verse: some View {
        VStack(alignment: .leading, spacing: large ? 10 : 4) {
            Text(entry.line)
                .font(.system(size: large ? 27 : (small ? 17 : 20), weight: .bold))
                .lineLimit(large ? 4 : (small ? 3 : 2))
                .minimumScaleFactor(0.73)
                .layoutPriority(1)
            if let translation = entry.translation, !translation.isEmpty {
                Text(translation)
                    .font(.system(size: large ? 17 : 13, weight: .medium))
                    .lineLimit(large ? 2 : 1)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(ink.opacity(0.82))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var tile: some View {
        let side: CGFloat = large ? 56 : (small ? 32 : 40)
        return artwork.frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: large ? 13 : 8, style: .continuous))
            .overlay(alignment: .bottomTrailing) {
                if entry.canSwitch {
                    Image(systemName: entry.coverOnly ? "text.quote" : "square.stack")
                        .font(.system(size: 9, weight: .bold)).foregroundStyle(.white)
                        .padding(3).background(.black.opacity(0.78), in: Circle())
                }
            }
            .contentShape(Rectangle())
    }

    @ViewBuilder private var artwork: some View {
        if let image = entry.artwork {
            if #available(iOS 18, *) {
                Image(uiImage: image).resizable().widgetAccentedRenderingMode(.fullColor).scaledToFill()
            } else {
                Image(uiImage: image).resizable().scaledToFill()
            }
        } else {
            Color.white.opacity(0.14).overlay { Image(systemName: "music.note") }
        }
    }

    @ViewBuilder private var status: some View {
        let badge = Image(systemName: entry.symbol)
            .font(.system(size: large ? 16 : 13, weight: .semibold))
            .frame(width: large ? 38 : 30, height: large ? 38 : 30)
            .accessibilityLabel(entry.playing ? "播放中" : "未播放")
        if !fullColor || opaque {
            badge.background(ink.opacity(0.14), in: Circle())
        } else {
            #if compiler(>=6.2)
            if #available(iOS 26.0, *) {
                badge.glassEffect(.regular, in: Circle())
            } else {
                badge.background(.ultraThinMaterial, in: Circle())
            }
            #else
            badge.background(.ultraThinMaterial, in: Circle())
            #endif
        }
    }
}

struct LyricHomeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: SharedStore.widgetKind, provider: LyricTimelineProvider()) { entry in
            LyricHomeWidgetView(entry: entry)
        }
        .configurationDisplayName("AurisMUSIC 歌詞")
        .description("跟著歌曲時間顯示當前歌詞及繁中翻譯。換句與動畫由 iOS 排程。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

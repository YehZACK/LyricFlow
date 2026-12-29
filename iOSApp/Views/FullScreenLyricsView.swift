import SwiftUI
import UIKit

/// Mobile-first full-screen lyrics combining:
/// - Fig 1 / Beautiful-Lyrics: distance-based depth blur, spring scroll, word-by-word glow & background vocals
/// - Fig 2: bottom artwork + title/artist + heart (favorite/sync) button + clean transport bar
/// - Fig 3: dynamic album-art dominant color extraction backdrop
struct FullScreenLyricsView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss

    @State private var baseFontSize: CGFloat = 28
    @State private var showControls: Bool = true
    @State private var meshPhase: Bool = false

    var body: some View {
        ZStack {
            albumColorBackdrop
                .ignoresSafeArea()

            // Gentle scrim to preserve crisp white lyric legibility over any album art palette
            LinearGradient(
                colors: [.black.opacity(0.18), .black.opacity(0.08), .black.opacity(0.38)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                // Top minimal handle & dismiss button (artwork/title moved cleanly to Fig 2 bottom dock)
                HStack {
                    Spacer()
                    Capsule()
                        .fill(.white.opacity(0.28))
                        .frame(width: 38, height: 4)
                    Spacer()
                }
                .padding(.top, 10)
                .overlay(alignment: .trailing) {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.75))
                            .frame(width: 32, height: 32)
                            .background(.white.opacity(0.12), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, 20)
                    .padding(.top, 6)
                }

                lyricsScrollCanvas
            }

            // Fig 2 bottom dock: Artwork + Title/Artist + Heart button + Transport controls
            if showControls {
                VStack {
                    Spacer()
                    bottomControlDock
                        .padding(.horizontal, 22)
                        .padding(.bottom, 18)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 13).repeatForever(autoreverses: true)) {
                meshPhase.toggle()
            }
        }
        .onTapGesture {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                showControls.toggle()
            }
        }
    }

    // MARK: - Fig 3: True Album-Art Color Extraction Backdrop
    private var albumColorBackdrop: some View {
        let palette = coordinator.artworkPalette
        return ZStack {
            LinearGradient(
                colors: [palette.primary, palette.secondary, palette.base],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .animation(.easeInOut(duration: 0.9), value: palette)

            // Softly blurred drifting album art texture underneath for depth
            if let img = coordinator.artworkImage {
                Image(uiImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .scaleEffect(meshPhase ? 1.48 : 1.28)
                    .rotationEffect(.degrees(meshPhase ? 12 : -8))
                    .blur(radius: 82)
                    .saturation(1.35)
                    .opacity(0.45)
            }

            // Subtle adaptive color glow orbs
            GeometryReader { geo in
                ZStack {
                    Circle()
                        .fill(palette.primary.opacity(0.65))
                        .frame(width: geo.size.width * 1.1)
                        .offset(
                            x: meshPhase ? -geo.size.width * 0.22 : geo.size.width * 0.14,
                            y: meshPhase ? -geo.size.height * 0.15 : geo.size.height * 0.08
                        )
                        .blur(radius: 90)

                    Circle()
                        .fill(palette.secondary.opacity(0.55))
                        .frame(width: geo.size.width * 0.95)
                        .offset(
                            x: meshPhase ? geo.size.width * 0.26 : -geo.size.width * 0.20,
                            y: meshPhase ? geo.size.height * 0.30 : -geo.size.height * 0.05
                        )
                        .blur(radius: 95)
                }
            }
        }
    }

    // MARK: - Immersive Scrolling Lyrics Canvas
    private var lyricsScrollCanvas: some View {
        Group {
            if let doc = coordinator.lyrics, !doc.lines.isEmpty {
                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        LazyVStack(alignment: .leading, spacing: 26) {
                            ForEach(Array(doc.lines.enumerated()), id: \.element.id) { idx, line in
                                BeautifulLyricRow(
                                    line: line,
                                    index: idx,
                                    activeIndex: coordinator.activeLineIndex,
                                    snapshot: coordinator.snapshot,
                                    offsetMs: coordinator.trackOffsetMs + coordinator.currentRoute.offsetMilliseconds + 350,
                                    baseFontSize: baseFontSize,
                                    showTranslation: coordinator.showTranslation
                                )
                                .id(idx)
                            }
                        }
                        .padding(.horizontal, 24)
                        .padding(.top, 56)
                        .padding(.bottom, 220)
                    }
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: .black, location: 0.08),
                                .init(color: .black, location: 0.72),
                                .init(color: .clear, location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .onChange(of: coordinator.activeLineIndex) { _, newIdx in
                        if let newIdx {
                            withAnimation(.spring(response: 0.62, dampingFraction: 0.84)) {
                                proxy.scrollTo(newIdx, anchor: UnitPoint(x: 0.5, y: 0.34))
                            }
                        }
                    }
                }
            } else {
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: coordinator.isMarkedInstrumental ? "waveform" : "text.alignleft")
                        .font(.system(size: 32, weight: .light))
                        .foregroundStyle(.white.opacity(0.45))
                    Text(coordinator.isMarkedInstrumental ? "純音樂欣賞中" : "尚無可顯示的同步歌詞")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.white.opacity(0.65))
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: - Fig 2: Bottom Track Info + Heart Favorite Button + Transport Row
    private var bottomControlDock: some View {
        @Bindable var coord = coordinator
        return VStack(spacing: 18) {
            // Track row with real album cover & Heart button
            HStack(spacing: 14) {
                albumThumbnail
                    .frame(width: 48, height: 48)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .shadow(color: .black.opacity(0.30), radius: 8, y: 3)

                VStack(alignment: .leading, spacing: 2) {
                    Text(coordinator.snapshot?.title ?? "等待播放音樂")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(coordinator.snapshot?.artist ?? coordinator.selectedSource.rawValue)
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(.white.opacity(0.68))
                        .lineLimit(1)
                }

                Spacer()

                Button {
                    let generator = UIImpactFeedbackGenerator(style: .light)
                    generator.impactOccurred()
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.55)) {
                        coordinator.toggleFavorite()
                    }
                } label: {
                    Image(systemName: coordinator.isFavorite ? "heart.fill" : "heart")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(coordinator.isFavorite ? Color(red: 0.98, green: 0.28, blue: 0.34) : .white.opacity(0.75))
                        .scaleEffect(coordinator.isFavorite ? 1.12 : 1.0)
                        .frame(width: 38, height: 38)
                }
                .buttonStyle(.plain)
            }

            // Transport & Utility row (matching Fig 2 clean layout)
            HStack {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        coord.showTranslation.toggle()
                    }
                } label: {
                    Image(systemName: "captions.bubble")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(coord.showTranslation ? .white : .white.opacity(0.45))
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)

                Spacer()

                if coordinator.selectedSource == .appleMusic {
                    HStack(spacing: 32) {
                        Button { coordinator.appleMusic.previousTrack() } label: {
                            Image(systemName: "backward.fill").font(.system(size: 22))
                        }
                        Button { coordinator.appleMusic.togglePlayPause() } label: {
                            Image(systemName: coordinator.snapshot?.isPlaying == true ? "pause.fill" : "play.fill")
                                .font(.system(size: 28))
                                .frame(width: 44, height: 44)
                        }
                        Button { coordinator.appleMusic.nextTrack() } label: {
                            Image(systemName: "forward.fill").font(.system(size: 22))
                        }
                    }
                    .foregroundStyle(.white)
                    .buttonStyle(.plain)
                }

                Spacer()

                Menu {
                    Button("小字") { baseFontSize = 23 }
                    Button("標準") { baseFontSize = 28 }
                    Button("大字") { baseFontSize = 33 }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.78))
                        .frame(width: 36, height: 36)
                }
            }
        }
    }

    @ViewBuilder
    private var albumThumbnail: some View {
        if let img = coordinator.artworkImage {
            Image(uiImage: img)
                .resizable()
                .aspectRatio(contentMode: .fill)
        } else if let urlStr = coordinator.snapshot?.artworkURLString, let url = URL(string: urlStr) {
            AsyncImage(url: url) { image in
                image.resizable().aspectRatio(contentMode: .fill)
            } placeholder: {
                placeholderArtwork
            }
        } else {
            placeholderArtwork
        }
    }

    private var placeholderArtwork: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.white.opacity(0.14))
            Image(systemName: "music.note")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(.white.opacity(0.8))
        }
    }
}

private struct BeautifulLyricRow: View {
    let line: LyricLine
    let index: Int
    let activeIndex: Int?
    let snapshot: PlaybackSnapshot?
    let offsetMs: Double
    let baseFontSize: CGFloat
    let showTranslation: Bool

    private var isBackgroundVocal: Bool {
        let t = line.text.trimmingCharacters(in: .whitespaces)
        return (t.hasPrefix("(") && t.hasSuffix(")")) || (t.hasPrefix("（") && t.hasSuffix("）"))
    }

    private var distance: Int {
        guard let activeIndex else { return 3 }
        return abs(index - activeIndex)
    }

    private var isActive: Bool {
        activeIndex == index
    }

    private var targetOpacity: Double {
        if isActive { return 1.0 }
        if distance == 1 { return 0.56 }
        if distance == 2 { return 0.36 }
        return 0.22
    }

    private var targetBlur: CGFloat {
        if isActive { return 0 }
        if distance == 1 { return 0.9 }
        if distance == 2 { return 1.9 }
        return 3.0
    }

    var body: some View {
        let fontSize = isBackgroundVocal ? baseFontSize * 0.78 : baseFontSize
        let rowAlignment: HorizontalAlignment = isBackgroundVocal ? .trailing : .leading

        VStack(alignment: rowAlignment, spacing: 6) {
            if isActive, !line.words.isEmpty, let snapshot {
                TimelineView(.animation(minimumInterval: 0.05)) { timeline in
                    let pos = snapshot.currentPosition(at: timeline.date, offsetMs: offsetMs)
                    KaraokeWordLineView(words: line.words, currentPosition: pos, fontSize: fontSize)
                }
            } else {
                Text(line.text)
                    .font(.system(size: fontSize, weight: isActive ? .bold : .semibold))
                    .foregroundStyle(.white.opacity(targetOpacity))
                    .lineSpacing(4)
                    .shadow(color: isActive ? .white.opacity(0.28) : .clear, radius: isActive ? 10 : 0)
            }

            if showTranslation, let trans = line.translatedText, !trans.isEmpty {
                Text(trans)
                    .font(.system(size: max(13, fontSize * 0.54), weight: .medium))
                    .foregroundStyle(.white.opacity(isActive ? 0.80 : targetOpacity * 0.65))
                    .lineSpacing(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: isBackgroundVocal ? .trailing : .leading)
        .scaleEffect(isActive ? 1.02 : 0.965, anchor: isBackgroundVocal ? .trailing : .leading)
        .offset(y: isActive ? -2 : 0)
        .blur(radius: targetBlur)
        .animation(.spring(response: 0.45, dampingFraction: 0.82), value: isActive)
        .animation(.easeOut(duration: 0.35), value: distance)
    }
}

private struct KaraokeWordLineView: View {
    let words: [LyricWord]
    let currentPosition: TimeInterval
    let fontSize: CGFloat

    var body: some View {
        words.reduce(Text("")) { acc, word in
            let isSung = currentPosition >= word.endTime
            let isCurrent = currentPosition >= word.startTime && currentPosition < word.endTime
            let color: Color = isSung ? .white : (isCurrent ? .white : .white.opacity(0.42))
            return acc + Text(word.text)
                .font(.system(size: fontSize, weight: .bold))
                .foregroundColor(color)
        }
        .lineSpacing(4)
        .shadow(color: .white.opacity(0.30), radius: 12)
    }
}

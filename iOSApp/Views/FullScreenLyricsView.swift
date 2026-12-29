import SwiftUI
import UIKit

// MARK: - Native iOS 26 Liquid Glass helper (with specular frosted fallback for iOS 17-25)
private extension View {
    @ViewBuilder
    func lfLiquidGlass<S: InsettableShape>(in shape: S) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self
                .glassEffect(.regular.interactive(), in: shape)
        } else {
            lfFallbackGlass(in: shape)
        }
        #else
        lfFallbackGlass(in: shape)
        #endif
    }

    private func lfFallbackGlass<S: InsettableShape>(in shape: S) -> some View {
        self
            .background(.ultraThinMaterial, in: shape)
            .overlay(
                shape.strokeBorder(
                    LinearGradient(
                        colors: [.white.opacity(0.36), .white.opacity(0.08), .white.opacity(0.20)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.8
                )
            )
            .shadow(color: .black.opacity(0.26), radius: 14, y: 6)
    }
}

/// Mobile-first full-screen lyrics with:
/// - Strict screen-width containment (backdrop isolated inside .background + .clipped())
/// - Dynamic album-art dominant color extraction backdrop (Fig 3)
/// - Bottom track info + album art + favorite heart button (Fig 2)
/// - Native iOS 26 Liquid Glass controls (.glassEffect)
struct FullScreenLyricsView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss

    @State private var baseFontSize: CGFloat = 28
    @State private var showControls: Bool = true
    @State private var meshPhase: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            // Top minimal handle & Liquid Glass dismiss button
            HStack {
                Spacer()
                Capsule()
                    .fill(.white.opacity(0.30))
                    .frame(width: 38, height: 4)
                Spacer()
            }
            .frame(height: 44)
            .overlay(alignment: .trailing) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))
                        .frame(width: 34, height: 34)
                }
                .lfLiquidGlass(in: Circle())
                .buttonStyle(.plain)
                .padding(.trailing, 20)
            }
            .padding(.top, 4)

            lyricsScrollCanvas

            // Bottom Liquid Glass dock (always constrained to safe screen width)
            if showControls {
                bottomControlDock
                    .padding(.horizontal, 18)
                    .padding(.top, 6)
                    .padding(.bottom, 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            // Isolating backdrop inside GeometryReader + .clipped() prevents horizontal overflow!
            GeometryReader { geo in
                albumColorBackdrop(size: geo.size)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
            }
            .ignoresSafeArea()
        }
        .onAppear {
            coordinator.forceSyncNow()
            coordinator.refreshAppleMusicPlaybackModes()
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

    // MARK: - Dynamic Album-Art Color Backdrop (Strictly Clipped)
    private func albumColorBackdrop(size: CGSize) -> some View {
        let palette = coordinator.artworkPalette
        return ZStack {
            LinearGradient(
                colors: [palette.primary, palette.secondary, palette.base],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .animation(.easeInOut(duration: 0.9), value: palette)

            if let img = coordinator.artworkImage {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size.width, height: size.height)
                    .scaleEffect(meshPhase ? 1.42 : 1.24)
                    .rotationEffect(.degrees(meshPhase ? 10 : -8))
                    .blur(radius: 78)
                    .saturation(1.35)
                    .opacity(0.45)
            }

            Circle()
                .fill(palette.primary.opacity(0.65))
                .frame(width: size.width * 1.15, height: size.width * 1.15)
                .offset(
                    x: meshPhase ? -size.width * 0.22 : size.width * 0.14,
                    y: meshPhase ? -size.height * 0.16 : size.height * 0.08
                )
                .blur(radius: 85)

            Circle()
                .fill(palette.secondary.opacity(0.55))
                .frame(width: size.width * 1.0, height: size.width * 1.0)
                .offset(
                    x: meshPhase ? size.width * 0.26 : -size.width * 0.20,
                    y: meshPhase ? size.height * 0.28 : -size.height * 0.05
                )
                .blur(radius: 90)

            LinearGradient(
                colors: [.black.opacity(0.18), .black.opacity(0.08), .black.opacity(0.36)],
                startPoint: .top,
                endPoint: .bottom
            )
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
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    coordinator.seek(to: line.startTime)
                                }
                                .id(idx)
                            }
                        }
                        .padding(.horizontal, 22)
                        .padding(.top, 36)
                        .padding(.bottom, 120)
                    }
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: .black, location: 0.08),
                                .init(color: .black, location: 0.86),
                                .init(color: .clear, location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .onAppear {
                        coordinator.forceSyncNow()
                        if let idx = coordinator.activeLineIndex {
                            proxy.scrollTo(idx, anchor: UnitPoint(x: 0.5, y: 0.34))
                        }
                    }
                    .task(id: doc.id) {
                        coordinator.forceSyncNow()
                        if let idx = coordinator.activeLineIndex {
                            proxy.scrollTo(idx, anchor: UnitPoint(x: 0.5, y: 0.34))
                        }
                        try? await Task.sleep(nanoseconds: 90_000_000)
                        coordinator.forceSyncNow()
                        if let idx = coordinator.activeLineIndex {
                            proxy.scrollTo(idx, anchor: UnitPoint(x: 0.5, y: 0.34))
                        }
                    }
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

    // MARK: - Native iOS 26 Liquid Glass Bottom Dock
    private var bottomControlDock: some View {
        @Bindable var coord = coordinator
        return VStack(spacing: 12) {
            // Glass Track Card: [Artwork] [Title / Artist] ... [Heart]
            HStack(spacing: 12) {
                albumThumbnail
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .shadow(color: .black.opacity(0.28), radius: 6, y: 2)

                VStack(alignment: .leading, spacing: 2) {
                    Text(coordinator.snapshot?.title ?? "等待播放音樂")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(coordinator.snapshot?.artist ?? coordinator.selectedSource.rawValue)
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(.white.opacity(0.72))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    let generator = UIImpactFeedbackGenerator(style: .light)
                    generator.impactOccurred()
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.55)) {
                        coordinator.toggleFavorite()
                    }
                } label: {
                    Image(systemName: coordinator.isFavorite ? "heart.fill" : "heart")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(coordinator.isFavorite ? Color(red: 0.98, green: 0.28, blue: 0.34) : .white.opacity(0.85))
                        .scaleEffect(coordinator.isFavorite ? 1.12 : 1.0)
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .lfLiquidGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous))

            // Live Playback Progress Bar (shows current elapsed & remaining time, supports tap/drag seek)
            if let snap = coordinator.snapshot, snap.duration > 0 {
                PlaybackProgressBar(
                    snapshot: snap,
                    onSeek: { targetTime in
                        coordinator.seek(to: targetTime)
                    }
                )
                .padding(.horizontal, 4)
            }

            // Apple Music 2-way synced Shuffle & Repeat pills
            if coordinator.selectedSource == .appleMusic {
                HStack(spacing: 12) {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) {
                            coordinator.toggleShuffle()
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "shuffle")
                                .font(.system(size: 14, weight: .semibold))
                            Text("隨機播放")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundStyle(coordinator.isShuffleEnabled ? Color.black.opacity(0.88) : .white.opacity(0.86))
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                        .background(
                            coordinator.isShuffleEnabled
                                ? AnyShapeStyle(Color.white.opacity(0.88))
                                : AnyShapeStyle(Color.clear),
                            in: Capsule()
                        )
                    }
                    .lfLiquidGlass(in: Capsule())
                    .buttonStyle(.plain)

                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) {
                            coordinator.cycleRepeatMode()
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: coordinator.repeatMode == .one ? "repeat.1" : "repeat")
                                .font(.system(size: 14, weight: .semibold))
                            Text(coordinator.repeatMode == .one ? "單曲重複" : (coordinator.repeatMode == .all ? "列表重複" : "重複播放"))
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundStyle(coordinator.repeatMode != .off ? Color.black.opacity(0.88) : .white.opacity(0.86))
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                        .background(
                            coordinator.repeatMode != .off
                                ? AnyShapeStyle(Color.white.opacity(0.88))
                                : AnyShapeStyle(Color.clear),
                            in: Capsule()
                        )
                    }
                    .lfLiquidGlass(in: Capsule())
                    .buttonStyle(.plain)
                }
            }

            // Separated Liquid Glass Control Row: [Translation]  [Prev | Play/Pause | Next]  [More]
            HStack(spacing: 14) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        coord.showTranslation.toggle()
                    }
                } label: {
                    Image(systemName: "captions.bubble")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(coord.showTranslation ? .white : .white.opacity(0.50))
                        .frame(width: 48, height: 48)
                }
                .lfLiquidGlass(in: Circle())
                .buttonStyle(.plain)

                Spacer(minLength: 4)

                if coordinator.selectedSource == .appleMusic {
                    HStack(spacing: 28) {
                        Button { coordinator.appleMusic.previousTrack() } label: {
                            Image(systemName: "backward.fill").font(.system(size: 19))
                        }
                        Button { coordinator.appleMusic.togglePlayPause() } label: {
                            Image(systemName: coordinator.snapshot?.isPlaying == true ? "pause.fill" : "play.fill")
                                .font(.system(size: 24))
                                .frame(width: 34, height: 34)
                        }
                        Button { coordinator.appleMusic.nextTrack() } label: {
                            Image(systemName: "forward.fill").font(.system(size: 19))
                        }
                    }
                    .foregroundStyle(.white)
                    .buttonStyle(.plain)
                    .padding(.horizontal, 26)
                    .frame(height: 48)
                    .lfLiquidGlass(in: Capsule())
                }

                Spacer(minLength: 4)

                Menu {
                    Button("小字") { baseFontSize = 23 }
                    Button("標準") { baseFontSize = 28 }
                    Button("大字") { baseFontSize = 33 }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.90))
                        .frame(width: 48, height: 48)
                }
                .lfLiquidGlass(in: Circle())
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
                .font(.system(size: 17, weight: .medium))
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

// MARK: - Live Interactive Playback Progress Bar
private struct PlaybackProgressBar: View {
    let snapshot: PlaybackSnapshot
    let onSeek: (TimeInterval) -> Void

    @State private var isDragging = false
    @State private var dragProgress: Double = 0

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { _ in
            let livePos = min(snapshot.duration, max(0, snapshot.currentPosition(offsetMs: 0)))
            let liveFraction = snapshot.duration > 0 ? livePos / snapshot.duration : 0
            let shownFraction = isDragging ? dragProgress : liveFraction
            let shownElapsed = shownFraction * snapshot.duration
            let shownRemaining = max(0, snapshot.duration - shownElapsed)

            VStack(spacing: 6) {
                GeometryReader { geo in
                    let width = max(1, geo.size.width)
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.24))
                            .frame(height: isDragging ? 7 : 5)

                        Capsule()
                            .fill(Color.white.opacity(0.92))
                            .frame(width: width * CGFloat(min(1, max(0, shownFraction))), height: isDragging ? 7 : 5)
                    }
                    .frame(maxHeight: .infinity, alignment: .center)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                isDragging = true
                                dragProgress = min(1, max(0, Double(value.location.x / width)))
                            }
                            .onEnded { value in
                                let finalFrac = min(1, max(0, Double(value.location.x / width)))
                                isDragging = false
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                onSeek(finalFrac * snapshot.duration)
                            }
                    )
                }
                .frame(height: 18)

                HStack {
                    Text(Self.formatTime(shownElapsed))
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.75))
                    Spacer()
                    Text("-\(Self.formatTime(shownRemaining))")
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.75))
                }
            }
        }
    }

    private static func formatTime(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        let mins = total / 60
        let secs = total % 60
        return String(format: "%d:%02d", mins, secs)
    }
}

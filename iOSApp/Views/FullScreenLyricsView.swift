import SwiftUI

/// Mobile-first SwiftUI full-screen lyrics inspired by sobrycen/beautiful-lyrics:
/// - Slowly drifting blurred dynamic cover-art color mesh background
/// - Distance-based depth blur, scale & opacity spring choreography
/// - Smooth word-by-word karaoke glow (when word timings exist) & active-line lift
/// - Automatic background-vocal styling for parenthetical lines
/// - Ergonomic one-handed floating translucent bottom controls
struct FullScreenLyricsView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss

    @State private var baseFontSize: CGFloat = 28
    @State private var showControls: Bool = true
    @State private var meshPhase: Bool = false

    var body: some View {
        ZStack {
            dynamicMeshBackground
                .ignoresSafeArea()

            // Subtle dark scrim to keep white lyrics effortless to read over any album art palette
            LinearGradient(
                colors: [.black.opacity(0.28), .black.opacity(0.18), .black.opacity(0.45)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                topHeaderBar
                    .padding(.horizontal, 20)
                    .padding(.top, 10)
                    .padding(.bottom, 8)

                lyricsScrollCanvas
            }

            // Floating one-handed bottom playback bar
            if showControls {
                VStack {
                    Spacer()
                    floatingBottomBar
                        .padding(.horizontal, 18)
                        .padding(.bottom, 16)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .statusBarHidden(false)
        .onAppear {
            withAnimation(.easeInOut(duration: 14).repeatForever(autoreverses: true)) {
                meshPhase.toggle()
            }
        }
        .onTapGesture {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                showControls.toggle()
            }
        }
    }

    // MARK: - Dynamic Blurred Color Mesh Background
    private var dynamicMeshBackground: some View {
        ZStack {
            Color(red: 0.06, green: 0.06, blue: 0.09)

            // Artwork backdrop (heavily blurred & saturated) when available
            if let urlStr = coordinator.snapshot?.artworkURLString, let url = URL(string: urlStr) {
                AsyncImage(url: url) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .scaleEffect(meshPhase ? 1.45 : 1.25)
                        .rotationEffect(.degrees(meshPhase ? 14 : -10))
                        .blur(radius: 72)
                        .saturation(1.6)
                        .opacity(0.85)
                } placeholder: {
                    EmptyView()
                }
            }

            // Drifting ambient gradient blobs (always alive even without artwork URL)
            GeometryReader { geo in
                ZStack {
                    Circle()
                        .fill(Color(red: 0.78, green: 0.32, blue: 0.28).opacity(0.45))
                        .frame(width: geo.size.width * 1.1)
                        .offset(
                            x: meshPhase ? -geo.size.width * 0.25 : geo.size.width * 0.15,
                            y: meshPhase ? -geo.size.height * 0.12 : geo.size.height * 0.18
                        )
                        .blur(radius: 85)

                    Circle()
                        .fill(Color(red: 0.24, green: 0.30, blue: 0.62).opacity(0.50))
                        .frame(width: geo.size.width * 1.0)
                        .offset(
                            x: meshPhase ? geo.size.width * 0.28 : -geo.size.width * 0.22,
                            y: meshPhase ? geo.size.height * 0.26 : -geo.size.height * 0.06
                        )
                        .blur(radius: 90)

                    Circle()
                        .fill(Color(red: 0.56, green: 0.24, blue: 0.52).opacity(0.38))
                        .frame(width: geo.size.width * 0.85)
                        .offset(
                            x: meshPhase ? -geo.size.width * 0.10 : geo.size.width * 0.25,
                            y: meshPhase ? geo.size.height * 0.42 : geo.size.height * 0.55
                        )
                        .blur(radius: 80)
                }
            }
        }
    }

    // MARK: - Top Compact Header
    private var topHeaderBar: some View {
        HStack(spacing: 12) {
            if let urlStr = coordinator.snapshot?.artworkURLString, let url = URL(string: urlStr) {
                AsyncImage(url: url) { image in
                    image.resizable().aspectRatio(contentMode: .fill)
                } placeholder: {
                    RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.12))
                }
                .frame(width: 40, height: 40)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .shadow(color: .black.opacity(0.25), radius: 6, y: 2)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(.white.opacity(0.12))
                    Image(systemName: "music.note")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                }
                .frame(width: 40, height: 40)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(coordinator.snapshot?.title ?? "等待播放音樂")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(coordinator.snapshot?.artist ?? coordinator.selectedSource.rawValue)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(.white.opacity(0.68))
                    .lineLimit(1)
            }

            Spacer()

            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(width: 34, height: 34)
                    .background(.white.opacity(0.14), in: Circle())
            }
            .buttonStyle(.plain)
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
                        .padding(.top, 70)
                        .padding(.bottom, 190)
                    }
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: .black, location: 0.08),
                                .init(color: .black, location: 0.82),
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

    // MARK: - One-Handed Floating Bottom Control Pill
    private var floatingBottomBar: some View {
        @Bindable var coord = coordinator
        return HStack(spacing: 14) {
            // Translation toggle
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    coord.showTranslation.toggle()
                }
            } label: {
                Text("譯")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(coord.showTranslation ? .black : .white.opacity(0.8))
                    .frame(width: 34, height: 34)
                    .background(coord.showTranslation ? Color.white : Color.white.opacity(0.14), in: Circle())
            }
            .buttonStyle(.plain)

            Spacer()

            // Transport controls (Apple Music direct control)
            if coordinator.selectedSource == .appleMusic {
                HStack(spacing: 22) {
                    Button { coordinator.appleMusic.previousTrack() } label: {
                        Image(systemName: "backward.fill").font(.system(size: 16))
                    }
                    Button { coordinator.appleMusic.togglePlayPause() } label: {
                        Image(systemName: coordinator.snapshot?.isPlaying == true ? "pause.fill" : "play.fill")
                            .font(.system(size: 20))
                            .frame(width: 42, height: 42)
                            .background(.white.opacity(0.18), in: Circle())
                    }
                    Button { coordinator.appleMusic.nextTrack() } label: {
                        Image(systemName: "forward.fill").font(.system(size: 16))
                    }
                }
                .foregroundStyle(.white)
                .buttonStyle(.plain)
            }

            Spacer()

            // Quick font-size toggle
            Menu {
                Button("小字") { baseFontSize = 23 }
                Button("標準") { baseFontSize = 28 }
                Button("大字") { baseFontSize = 33 }
            } label: {
                Text("Aa")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                    .frame(width: 34, height: 34)
                    .background(.white.opacity(0.14), in: Circle())
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial.opacity(0.9), in: Capsule())
        .overlay(
            Capsule().strokeBorder(.white.opacity(0.16), lineWidth: 0.6)
        )
        .shadow(color: .black.opacity(0.28), radius: 18, y: 8)
    }
}

/// Renders an individual lyric line with Beautiful-Lyrics style depth blur, lift, and karaoke word glow.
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
            // Word-by-word karaoke sweep when Enhanced LRC / TTML word timings exist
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

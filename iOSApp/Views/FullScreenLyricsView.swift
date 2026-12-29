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
    @State private var dragDismissOffset: CGFloat = 0
    @State private var controlsAutoHideTask: Task<Void, Never>?

    var body: some View {
        ZStack {
            // 1. Base color fills 100% of physical screen (eliminates any bottom/side black safe-area bar)
            coordinator.artworkPalette.base
                .ignoresSafeArea()

            // 2. Full-bleed dynamic album backdrop expanding across all safeAreaInsets
            GeometryReader { fullGeo in
                let fullW = fullGeo.size.width + fullGeo.safeAreaInsets.leading + fullGeo.safeAreaInsets.trailing
                let fullH = fullGeo.size.height + fullGeo.safeAreaInsets.top + fullGeo.safeAreaInsets.bottom
                albumColorBackdrop(size: CGSize(width: fullW, height: fullH))
                    .frame(width: fullW, height: fullH)
                    .clipped()
            }
            .ignoresSafeArea()

            // 3. Safe-area-aware foreground content
            GeometryReader { safeGeo in
                let isLandscape = safeGeo.size.width > safeGeo.size.height

                VStack(spacing: 0) {
                    topHeaderBar(isLandscape: isLandscape)

                    if isLandscape {
                        landscapeBody(size: safeGeo.size)
                    } else {
                        ZStack(alignment: .bottom) {
                            lyricsScrollCanvas
                                .simultaneousGesture(
                                    DragGesture(minimumDistance: 18)
                                        .onEnded { value in
                                            // Swipe down in the middle area reveals bottom controls & restarts 3s auto-hide
                                            if value.translation.height > 28 && abs(value.translation.height) > abs(value.translation.width) {
                                                revealControlsAndScheduleHide()
                                            }
                                        }
                                )

                            if showControls {
                                bottomControlDock
                                    .padding(.horizontal, 18)
                                    .padding(.top, 10)
                                    .padding(.bottom, 12)
                                    .background(
                                        LinearGradient(
                                            colors: [.clear, coordinator.artworkPalette.base.opacity(0.68), coordinator.artworkPalette.base.opacity(0.92)],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                        .ignoresSafeArea(edges: .bottom)
                                    )
                                    .simultaneousGesture(
                                        TapGesture().onEnded {
                                            resetControlsAutoHideTimer()
                                        }
                                    )
                                    .transition(.move(edge: .bottom).combined(with: .opacity))
                            }
                        }
                    }
                }
                .frame(width: safeGeo.size.width, height: safeGeo.size.height)
                .offset(y: dragDismissOffset)
            }
        }
        .onAppear {
            coordinator.forceSyncNow()
            coordinator.refreshAppleMusicPlaybackModes()
            resetControlsAutoHideTimer()
            withAnimation(.easeInOut(duration: 13).repeatForever(autoreverses: true)) {
                meshPhase.toggle()
            }
        }
        .onDisappear {
            controlsAutoHideTask?.cancel()
            controlsAutoHideTask = nil
        }
        .onTapGesture {
            if showControls {
                hideControlsNow()
            } else {
                revealControlsAndScheduleHide()
            }
        }
    }

    private func revealControlsAndScheduleHide() {
        withAnimation(.spring(response: 0.36, dampingFraction: 0.86)) {
            showControls = true
        }
        resetControlsAutoHideTimer()
    }

    private func hideControlsNow() {
        controlsAutoHideTask?.cancel()
        controlsAutoHideTask = nil
        withAnimation(.spring(response: 0.36, dampingFraction: 0.88)) {
            showControls = false
        }
    }

    private func resetControlsAutoHideTimer() {
        controlsAutoHideTask?.cancel()
        controlsAutoHideTask = Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                withAnimation(.spring(response: 0.42, dampingFraction: 0.88)) {
                    showControls = false
                }
            }
        }
    }

    // MARK: - Top Header Bar (Left Rotate + Center Swipe-Down Grabber + Right Dismiss)
    private func topHeaderBar(isLandscape: Bool) -> some View {
        ZStack {
            // Swipe-down grabber zone
            VStack {
                Capsule()
                    .fill(.white.opacity(0.40))
                    .frame(width: 42, height: 5)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 6)
                    .onChanged { value in
                        if value.translation.height > 0 {
                            dragDismissOffset = value.translation.height
                        }
                    }
                    .onEnded { value in
                        if value.translation.height > 85 || value.predictedEndTranslation.height > 140 {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            dismissLyrics(wasLandscape: isLandscape)
                        } else {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
                                dragDismissOffset = 0
                            }
                        }
                    }
            )

            HStack {
                // Top-left Orientation Toggle (Portrait <-> Landscape)
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    toggleOrientation(currentlyLandscape: isLandscape)
                } label: {
                    Image(systemName: isLandscape ? "rectangle.portrait.rotate" : "rectangle.landscape.rotate")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))
                        .frame(width: 34, height: 34)
                }
                .lfLiquidGlass(in: Circle())
                .buttonStyle(.plain)

                Spacer()

                // Top-right Dismiss Button
                Button {
                    dismissLyrics(wasLandscape: isLandscape)
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))
                        .frame(width: 34, height: 34)
                }
                .lfLiquidGlass(in: Circle())
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
        }
        .frame(height: isLandscape ? 40 : 48)
        .padding(.top, isLandscape ? 2 : 4)
    }

    // MARK: - Apple Music Style Landscape Split-Screen (Left Artwork + Controls | Right Lyrics)
    private func landscapeBody(size: CGSize) -> some View {
        @Bindable var coord = coordinator
        let leftWidth = min(max(size.width * 0.38, 260), 340)
        let artSize = min(max(size.height * 0.42, 120), 178)

        return HStack(spacing: 24) {
            // Left Column: Album Art + Track Info + Progress + Compact Controls
            VStack(spacing: 12) {
                Spacer(minLength: 2)

                albumThumbnail
                    .frame(width: artSize, height: artSize)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .shadow(color: .black.opacity(0.38), radius: 18, y: 8)

                // Title + Artist + Favorite Heart
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(coordinator.snapshot?.title ?? "等待播放音樂")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(coordinator.snapshot?.artist ?? coordinator.selectedSource.rawValue)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.white.opacity(0.72))
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.55)) {
                            coordinator.toggleFavorite()
                        }
                    } label: {
                        Image(systemName: coordinator.isFavorite ? "heart.fill" : "heart")
                            .font(.system(size: 19, weight: .medium))
                            .foregroundStyle(coordinator.isFavorite ? Color(red: 0.98, green: 0.28, blue: 0.34) : .white.opacity(0.85))
                            .frame(width: 34, height: 34)
                    }
                    .buttonStyle(.plain)
                }

                // Live Progress Bar
                if let snap = coordinator.snapshot, snap.duration > 0 {
                    PlaybackProgressBar(
                        snapshot: snap,
                        onSeek: { coordinator.seek(to: $0) }
                    )
                }

                // Compact Transport + Shuffle/Repeat + Translation
                HStack(spacing: 12) {
                    if coordinator.selectedSource == .appleMusic {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            coordinator.toggleShuffle()
                        } label: {
                            Image(systemName: "shuffle")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(coordinator.isShuffleEnabled ? Color.black.opacity(0.88) : .white.opacity(0.82))
                                .frame(width: 34, height: 34)
                                .background(
                                    coordinator.isShuffleEnabled ? AnyShapeStyle(Color.white.opacity(0.88)) : AnyShapeStyle(Color.clear),
                                    in: Circle()
                                )
                        }
                        .lfLiquidGlass(in: Circle())
                        .buttonStyle(.plain)

                        HStack(spacing: 18) {
                            Button { coordinator.appleMusic.previousTrack() } label: {
                                Image(systemName: "backward.fill").font(.system(size: 16))
                            }
                            Button { coordinator.appleMusic.togglePlayPause() } label: {
                                Image(systemName: coordinator.snapshot?.isPlaying == true ? "pause.fill" : "play.fill")
                                    .font(.system(size: 20))
                                    .frame(width: 28, height: 28)
                            }
                            Button { coordinator.appleMusic.nextTrack() } label: {
                                Image(systemName: "forward.fill").font(.system(size: 16))
                            }
                        }
                        .foregroundStyle(.white)
                        .buttonStyle(.plain)
                        .padding(.horizontal, 16)
                        .frame(height: 38)
                        .lfLiquidGlass(in: Capsule())

                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            coordinator.cycleRepeatMode()
                        } label: {
                            Image(systemName: coordinator.repeatMode == .one ? "repeat.1" : "repeat")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(coordinator.repeatMode != .off ? Color.black.opacity(0.88) : .white.opacity(0.82))
                                .frame(width: 34, height: 34)
                                .background(
                                    coordinator.repeatMode != .off ? AnyShapeStyle(Color.white.opacity(0.88)) : AnyShapeStyle(Color.clear),
                                    in: Circle()
                                )
                        }
                        .lfLiquidGlass(in: Circle())
                        .buttonStyle(.plain)
                    }

                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            coord.showTranslation.toggle()
                        }
                    } label: {
                        Image(systemName: "captions.bubble")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(coord.showTranslation ? .white : .white.opacity(0.50))
                            .frame(width: 34, height: 34)
                    }
                    .lfLiquidGlass(in: Circle())
                    .buttonStyle(.plain)
                }

                Spacer(minLength: 2)
            }
            .frame(width: leftWidth)
            .padding(.bottom, 8)

            // Right Column: Full-height Synchronized Lyrics (strictly clipped within column)
            lyricsScrollCanvas
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
        }
        .padding(.horizontal, 20)
    }

    private func toggleOrientation(currentlyLandscape: Bool) {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        let target: UIInterfaceOrientationMask = currentlyLandscape ? .portrait : .landscapeRight
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: target)) { _ in }
    }

    private func dismissLyrics(wasLandscape: Bool) {
        if wasLandscape, let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene {
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait)) { _ in }
        }
        dismiss()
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
                        let totalOffsetMs = coordinator.trackOffsetMs + coordinator.currentRoute.offsetMilliseconds + 350
                        LazyVStack(alignment: .leading, spacing: 28) {
                            // Spicy Lyrics / Apple Music 3-dot intro countdown before first lyric starts
                            if coordinator.activeLineIndex == nil,
                               let firstLine = doc.lines.first,
                               firstLine.startTime >= 1.8,
                               let snap = coordinator.snapshot {
                                SpicyInterludeDotsView(
                                    snapshot: snap,
                                    offsetMs: totalOffsetMs,
                                    gapStart: 0,
                                    gapEnd: firstLine.startTime
                                )
                                .id(-1)
                                .transition(.scale(scale: 0.4, anchor: .leading).combined(with: .opacity))
                            }

                            ForEach(Array(doc.lines.enumerated()), id: \.element.id) { idx, line in
                                BeautifulLyricRow(
                                    line: line,
                                    index: idx,
                                    activeIndex: coordinator.activeLineIndex,
                                    snapshot: coordinator.snapshot,
                                    offsetMs: totalOffsetMs,
                                    baseFontSize: baseFontSize,
                                    showTranslation: coordinator.showTranslation
                                )
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    coordinator.seek(to: line.startTime)
                                }
                                .id(idx)

                                // Spicy Lyrics 3-dot instrumental interlude countdown during long gaps between lines
                                if coordinator.activeLineIndex == idx,
                                   idx + 1 < doc.lines.count,
                                   let snap = coordinator.snapshot {
                                    let nextStart = doc.lines[idx + 1].startTime
                                    let vocalEnd: TimeInterval = {
                                        if let lastWordEnd = line.words.last?.endTime {
                                            return lastWordEnd
                                        }
                                        let estVocalDur = min(4.2, max(2.0, Double(line.text.count) * 0.085))
                                        return line.startTime + estVocalDur
                                    }()
                                    if nextStart - vocalEnd >= 3.2 {
                                        SpicyInterludeDotsView(
                                            snapshot: snap,
                                            offsetMs: totalOffsetMs,
                                            gapStart: vocalEnd,
                                            gapEnd: nextStart
                                        )
                                        .transition(.scale(scale: 0.4, anchor: .leading).combined(with: .opacity))
                                    }
                                }
                            }
                        }
                        .animation(.spring(duration: 0.55, bounce: 0.12), value: coordinator.activeLineIndex)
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
                            proxy.scrollTo(idx, anchor: UnitPoint(x: 0.5, y: 0.30))
                        }
                    }
                    .task(id: doc.id) {
                        coordinator.forceSyncNow()
                        if let idx = coordinator.activeLineIndex {
                            proxy.scrollTo(idx, anchor: UnitPoint(x: 0.5, y: 0.30))
                        }
                        try? await Task.sleep(nanoseconds: 90_000_000)
                        coordinator.forceSyncNow()
                        if let idx = coordinator.activeLineIndex {
                            proxy.scrollTo(idx, anchor: UnitPoint(x: 0.5, y: 0.30))
                        }
                    }
                    .onChange(of: coordinator.activeLineIndex) { _, newIdx in
                        if let newIdx {
                            withAnimation(.spring(duration: 0.78, bounce: 0.06)) {
                                proxy.scrollTo(newIdx, anchor: UnitPoint(x: 0.5, y: 0.30))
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
                        resetControlsAutoHideTimer()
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

    private var signedDistance: Int {
        guard let activeIndex else { return index + 1 }
        return index - activeIndex
    }

    private var absDistance: Int {
        abs(signedDistance)
    }

    private var isActive: Bool {
        activeIndex == index
    }

    private var targetOpacity: Double {
        if isActive { return 1.0 }
        if signedDistance < 0 {
            return absDistance == 1 ? 0.25 : 0.14
        }
        switch absDistance {
        case 1: return 0.48
        case 2: return 0.33
        case 3: return 0.21
        default: return 0.13
        }
    }

    private var targetBlur: CGFloat {
        if isActive { return 0 }
        if signedDistance < 0 {
            return absDistance == 1 ? 2.4 : 4.2
        }
        switch absDistance {
        case 1: return 1.4
        case 2: return 2.8
        case 3: return 4.2
        default: return 5.4
        }
    }

    private var targetScale: CGFloat {
        if isActive { return 1.0 }
        switch absDistance {
        case 1: return 0.945
        case 2: return 0.92
        default: return 0.895
        }
    }

    private var waveOffsetY: CGFloat {
        if isActive { return -2 }
        if signedDistance < 0 { return -7 }
        return CGFloat(min(signedDistance, 4)) * 4.2
    }

    private var cascadeDelay: Double {
        if isActive { return 0 }
        return min(Double(absDistance) * 0.042, 0.22)
    }

    var body: some View {
        let fontSize = isBackgroundVocal ? baseFontSize * 0.78 : baseFontSize
        let rowAlignment: HorizontalAlignment = isBackgroundVocal ? .trailing : .leading
        let textAlignment: TextAlignment = isBackgroundVocal ? .trailing : .leading

        VStack(alignment: rowAlignment, spacing: 6) {
            if isActive, !line.words.isEmpty, let snapshot {
                // Real vocal/word-by-word timestamps available: follow singer syllable-by-syllable
                TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
                    let pos = snapshot.currentPosition(at: timeline.date, offsetMs: offsetMs)
                    AppleMusicSweepText(
                        line: line,
                        currentPosition: pos,
                        fontSize: fontSize,
                        textAlignment: textAlignment
                    )
                }
            } else {
                // Line-timed lyrics: illuminate cleanly in crisp white on beat (never fake-sweep off-tempo)
                Text(line.text)
                    .font(.system(size: fontSize, weight: .bold))
                    .tracking(-0.35)
                    .foregroundStyle(.white.opacity(targetOpacity))
                    .multilineTextAlignment(textAlignment)
                    .lineSpacing(3.5)
                    .shadow(color: isActive ? .white.opacity(0.26) : .clear, radius: isActive ? 10 : 0)
            }

            if showTranslation, let trans = line.translatedText, !trans.isEmpty {
                Text(trans)
                    .font(.system(size: max(13, fontSize * 0.52), weight: .medium))
                    .foregroundStyle(.white.opacity(isActive ? 0.76 : targetOpacity * 0.72))
                    .multilineTextAlignment(textAlignment)
                    .lineSpacing(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: isBackgroundVocal ? .trailing : .leading)
        .scaleEffect(targetScale, anchor: isBackgroundVocal ? .trailing : .leading)
        .offset(y: waveOffsetY)
        .blur(radius: targetBlur)
        .animation(.spring(duration: 0.72, bounce: 0.06).delay(cascadeDelay), value: activeIndex)
    }
}

/// Apple Music Sing-style 60fps feathered horizontal glow sweep across wrapped lines.
private struct AppleMusicSweepText: View {
    let line: LyricLine
    let currentPosition: TimeInterval
    let fontSize: CGFloat
    let textAlignment: TextAlignment

    private var normalizedProgress: Double {
        if !line.words.isEmpty {
            let totalChars = max(1, line.words.reduce(0) { $0 + $1.text.count })
            var sungChars: Double = 0
            for word in line.words {
                let wLen = Double(word.text.count)
                if currentPosition >= word.endTime {
                    sungChars += wLen
                } else if currentPosition > word.startTime {
                    let dur = max(0.08, word.endTime - word.startTime)
                    let frac = min(1.0, max(0.0, (currentPosition - word.startTime) / dur))
                    sungChars += wLen * frac
                    break
                } else {
                    break
                }
            }
            return min(1.0, max(0.0, sungChars / Double(totalChars)))
        } else {
            let rawDur = max(0.8, line.endTime - line.startTime)
            // Finish illuminating slightly before line end so phrasing feels responsive like Apple Music
            let effectiveDur = max(0.7, rawDur * 0.88)
            let linear = min(1.0, max(0.0, (currentPosition - line.startTime) / effectiveDur))
            // Gentle ease-out curve for silky vocal glide
            return 1.0 - pow(1.0 - linear, 1.25)
        }
    }

    var body: some View {
        let chars = Array(line.text)
        let total = Double(max(1, chars.count))
        let feather = max(3.5, total * 0.14)
        let head = normalizedProgress * (total + feather)

        chars.enumerated().reduce(Text("")) { acc, pair in
            let idx = Double(pair.offset)
            let alpha = min(1.0, max(0.0, (head - idx) / feather))
            let opacity = 0.36 + 0.64 * alpha
            return acc + Text(String(pair.element))
                .foregroundColor(.white.opacity(opacity))
        }
        .font(.system(size: fontSize, weight: .bold))
        .tracking(-0.35)
        .multilineTextAlignment(textAlignment)
        .lineSpacing(3.5)
        .shadow(color: .white.opacity(0.24), radius: 10)
    }
}

// MARK: - Spicy Lyrics / Apple Music 3-Dot Musical Interlude Countdown
private struct SpicyInterludeDotsView: View {
    let snapshot: PlaybackSnapshot
    let offsetMs: Double
    let gapStart: TimeInterval
    let gapEnd: TimeInterval

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
            let pos = snapshot.currentPosition(at: timeline.date, offsetMs: offsetMs)
            let totalGap = max(0.5, gapEnd - gapStart)
            let rawProgress = (pos - gapStart) / totalGap
            let isVisible = pos >= gapStart - 0.05 && pos < gapEnd

            if isVisible {
                let p = min(1.0, max(0.0, rawProgress))
                // Final beat pop-out right before next lyric enters
                let exitScale: CGFloat = p > 0.94 ? max(0.01, CGFloat(1.0 - (p - 0.94) / 0.06)) : 1.0
                let exitOpacity: Double = p > 0.94 ? max(0.0, 1.0 - (p - 0.94) / 0.06) : 1.0

                HStack(spacing: 11) {
                    ForEach(0..<3, id: \.self) { dotIdx in
                        let segStart = Double(dotIdx) / 3.0
                        let segEnd = Double(dotIdx + 1) / 3.0
                        let local = min(1.0, max(0.0, (p - segStart) / (segEnd - segStart)))
                        let isLit = p >= segStart
                        // Smooth breath swell as each dot lights up in sequence
                        let dotScale: CGFloat = isLit
                            ? (0.92 + 0.36 * CGFloat(sin(local * .pi * 0.5)) + 0.08 * CGFloat(sin(local * .pi)))
                            : 0.78
                        let dotOpacity: Double = isLit ? (0.34 + 0.66 * local) : 0.30
                        let glowRadius: CGFloat = isLit ? CGFloat(9.0 * local) : 0

                        Circle()
                            .fill(Color.white.opacity(dotOpacity))
                            .frame(width: 12, height: 12)
                            .scaleEffect(dotScale)
                            .shadow(color: .white.opacity(isLit ? 0.72 * local : 0), radius: glowRadius)
                    }
                }
                .padding(.vertical, 6)
                .scaleEffect(exitScale, anchor: .leading)
                .opacity(exitOpacity)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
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
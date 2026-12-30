import SwiftUI
import UIKit

/// Mobile-first full-screen lyrics with:
/// - Strict screen-width containment (backdrop isolated inside .background + .clipped())
/// - Dynamic album-art dominant color extraction backdrop (Fig 3)
/// - Bottom track info + album art + favorite heart button (Fig 2)
/// - Native iOS 26 Liquid Glass controls (.glassEffect)
struct FullScreenLyricsView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.colorScheme) private var colorScheme

    private var playerBase: Color {
        colorScheme == .dark ? coordinator.artworkPalette.base : LFDesign.canvas
    }

    @Environment(\.dismiss) private var dismiss

    @State private var baseFontSize: CGFloat = 31
    @State private var showControls: Bool = true
    @State private var dragDismissOffset: CGFloat = 0
    @State private var controlsAutoHideTask: Task<Void, Never>?
    @State private var isUserScrollingLyrics: Bool = false
    @State private var scrollIdleTask: Task<Void, Never>?
    @State private var showQueueSheet: Bool = false
    @State private var showLyricsMode: Bool = true
    @Namespace private var artworkMorphNamespace

    var body: some View {
        ZStack {
            // 1. Base color fills 100% of physical screen (eliminates any bottom/side black safe-area bar)
            playerBase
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
                    if isLandscape {
                        topHeaderBar(isLandscape: true)
                        landscapeBody(size: safeGeo.size)
                    } else if showLyricsMode {
                        topHeaderBar(isLandscape: false)
                        ZStack(alignment: .bottom) {
                            lyricsScrollCanvas
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    if showControls {
                                        hideControlsNow()
                                    } else {
                                        revealControlsAndScheduleHide()
                                    }
                                }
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
                                            colors: [.clear, playerBase.opacity(0.68), playerBase.opacity(0.92)],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                        .ignoresSafeArea(edges: .bottom)
                                    )

                                    .transition(.move(edge: .bottom).combined(with: .opacity))
                            }
                        }
                        .transition(.opacity)
                    } else {
                        artworkNowPlayingBody(size: safeGeo.size)
                            .transition(.opacity)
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
        }
        .onDisappear {
            controlsAutoHideTask?.cancel()
            controlsAutoHideTask = nil
            scrollIdleTask?.cancel()
            scrollIdleTask = nil
        }
        .sheet(isPresented: $showQueueSheet) {
            AppleMusicQueueSheet(
                openMusicApp: openMusicApp,
                toggleLandscape: {
                    showQueueSheet = false
                    toggleOrientation(currentlyLandscape: false)
                }
            )
            .environment(coordinator)
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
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

    // MARK: - Top Header Bar (Apple Music Style: Always-Visible Track Header in Portrait)
    private func topHeaderBar(isLandscape: Bool) -> some View {
        VStack(spacing: 4) {
            // Center swipe-down grabber bar (swipe down to close page)
            ZStack {
                VStack {
                    Capsule()
                        .fill(Color.primary.opacity(0.36))
                        .frame(width: 48, height: 5)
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

            }
            .frame(height: isLandscape ? 18 : 26)
            .padding(.top, isLandscape ? 6 : 6)

            // Always-visible Apple Music-style frameless album header (Portrait only; never auto-hides)
            if !isLandscape {
                HStack(spacing: 14) {
                    // Tapping album artwork opens Apple Music (66x66 matching Apple Music screenshot)
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        openMusicApp()
                    } label: {
                        albumThumbnail
                            .frame(width: 74, height: 74)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .matchedGeometryEffect(id: "heroAlbumArtwork", in: artworkMorphNamespace)
                            .shadow(color: .black.opacity(0.30), radius: 10, y: 4)
                    }
                    .buttonStyle(.plain)

                    VStack(alignment: .leading, spacing: 3) {
                        AppleMusicMarqueeText(
                            text: coordinator.snapshot?.title ?? "等待播放音樂",
                            font: .system(size: 16, weight: .semibold),
                            color: Color.primary
                        )
                        AppleMusicMarqueeText(
                            text: coordinator.snapshot?.artist ?? coordinator.selectedSource.rawValue,
                            font: .system(size: 15, weight: .regular),
                            color: Color.primary.opacity(0.68)
                        )
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    // Landscape orientation button (replaces star, 44pt reliable hit target)
                    HStack(spacing: 0) {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            toggleOrientation(currentlyLandscape: false)
                        } label: {
                            Image(systemName: "rectangle.landscape.rotate")
                                .font(.system(size: 18, weight: .medium))
                                .foregroundStyle(Color.primary.opacity(0.90))
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        // More / Lyric Source Switcher, Font Size & Close Menu
                        Menu {
                            Button("切換橫向模式", systemImage: "rectangle.landscape.rotate") {
                                toggleOrientation(currentlyLandscape: false)
                            }
                            Button("重新搜尋歌詞", systemImage: "arrow.clockwise") {
                                if let snap = coordinator.snapshot {
                                    Task {
                                        await coordinator.manualSearch(title: snap.title, artist: snap.artist)
                                        if let first = coordinator.candidateLyrics.first {
                                            coordinator.selectCandidateLyric(first)
                                        }
                                    }
                                }
                            }
                            Divider()
                            Button("歌詞提前 0.5 秒", systemImage: "backward.frame") {
                                coordinator.updateTrackOffset(coordinator.trackOffsetMs - 500)
                            }
                            Button("歌詞延後 0.5 秒", systemImage: "forward.frame") {
                                coordinator.updateTrackOffset(coordinator.trackOffsetMs + 500)
                            }
                            if coordinator.trackOffsetMs != 0 {
                                Button("重置歌詞時間（目前 \(Int(coordinator.trackOffsetMs))ms）", systemImage: "arrow.uturn.backward") {
                                    coordinator.updateTrackOffset(0)
                                }
                            }
                            Divider()
                            Button(coordinator.showTranslation ? "隱藏繁中翻譯" : "顯示繁中翻譯", systemImage: "captions.bubble") {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    coordinator.showTranslation.toggle()
                                }
                            }
                            Divider()
                            Button("小字") { baseFontSize = 23 }
                            Button("標準") { baseFontSize = 28 }
                            Button("大字") { baseFontSize = 33 }
                            Divider()
                            openMusicMenuItem
                            Button("關閉提詞機", systemImage: "chevron.down") {
                                dismissLyrics(wasLandscape: false)
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 19, weight: .semibold))
                                .foregroundStyle(Color.primary.opacity(0.88))
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                    }
                }
                .padding(.leading, 26)
                .padding(.trailing, 14)
                .padding(.top, 4)
                .padding(.bottom, 8)
            }
        }
    }

    // MARK: - Apple Music Full-Bleed Artwork Now Playing View (with Living Ken Burns & Beat Pulse)
    private func artworkNowPlayingBody(size: CGSize) -> some View {
        let heroHeight = max(size.height * 0.56, 320)

        return ZStack(alignment: .top) {
            // Full-bleed living album artwork with subtle Ken Burns motion & beat breathing
            TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !(coordinator.snapshot?.isPlaying ?? false))) { timeline in
                let now = timeline.date.timeIntervalSinceReferenceDate
                let beatPhase = now * 1.92
                let kick = pow(max(0.0, sin(beatPhase * .pi)), 5.0)
                let kbScale: CGFloat = 1.05 + 0.045 * CGFloat(sin(now * 0.19)) + 0.016 * CGFloat(kick)
                let kbX: CGFloat = 12 * CGFloat(sin(now * 0.13))
                let kbY: CGFloat = 8 * CGFloat(cos(now * 0.17))

                albumThumbnail
                    .frame(width: size.width, height: heroHeight)
                    .scaleEffect(kbScale)
                    .offset(x: kbX, y: kbY)
                    .frame(width: size.width, height: heroHeight)
                    .clipped()
                    .matchedGeometryEffect(id: "heroAlbumArtwork", in: artworkMorphNamespace)
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .black, location: 0.0),
                                .init(color: .black, location: 0.64),
                                .init(color: .clear, location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            }
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)

            // Foreground: Grabber + Track Info + Progress + Controls
            VStack(spacing: 0) {
                // Swipe-down grabber bar
                Capsule()
                    .fill(Color.primary.opacity(0.42))
                    .frame(width: 44, height: 5)
                    .padding(.top, 8)
                    .padding(.bottom, 12)
                    .frame(maxWidth: .infinity)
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
                                    dismissLyrics(wasLandscape: false)
                                } else {
                                    withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
                                        dragDismissOffset = 0
                                    }
                                }
                            }
                    )

                Spacer(minLength: 0)

                VStack(spacing: 22) {
                    // Track title & artist + `...` menu (matches Apple Music Now Playing layout)
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            AppleMusicMarqueeText(
                                text: coordinator.snapshot?.title ?? "等待播放音樂",
                                font: .system(size: 22, weight: .bold),
                                color: Color.primary
                            )
                            .frame(height: 28)

                            AppleMusicMarqueeText(
                                text: coordinator.snapshot?.artist ?? coordinator.selectedSource.rawValue,
                                font: .system(size: 18, weight: .regular),
                                color: Color.primary.opacity(0.72)
                            )
                            .frame(height: 24)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        Menu {
                            Button(coordinator.showTranslation ? "隱藏繁中翻譯" : "顯示繁中翻譯", systemImage: "captions.bubble") {
                                coordinator.showTranslation.toggle()
                            }
                            Button("切換橫向模式", systemImage: "rectangle.landscape.rotate") {
                                toggleOrientation(currentlyLandscape: false)
                            }
                            Divider()
                            openMusicMenuItem
                            Button("關閉播放器", systemImage: "chevron.down") {
                                dismissLyrics(wasLandscape: false)
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(Color.primary.opacity(0.92))
                                .frame(width: 38, height: 38)
                                .background(Color.primary.opacity(0.14), in: Circle())
                                .contentShape(Circle())
                        }
                    }

                    // Live interactive playback progress bar
                    if let snap = coordinator.snapshot, snap.duration > 0 {
                        PlaybackProgressBar(
                            snapshot: snap,
                            onSeek: { targetTime in
                                coordinator.seek(to: targetTime)
                            }
                        )
                    }

                    // Large bold Apple Music-style playback controls
                    if coordinator.selectedSource == .appleMusic {
                        HStack(spacing: 42) {
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                coordinator.appleMusic.previousTrack()
                            } label: {
                                Image(systemName: "backward.fill")
                                    .font(.system(size: 32, weight: .semibold))
                                    .frame(width: 52, height: 52)
                                    .contentShape(Rectangle())
                            }

                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                coordinator.appleMusic.togglePlayPause()
                            } label: {
                                Image(systemName: coordinator.snapshot?.isPlaying == true ? "pause.fill" : "play.fill")
                                    .font(.system(size: 40, weight: .semibold))
                                    .frame(width: 60, height: 60)
                                    .contentShape(Rectangle())
                            }

                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                coordinator.appleMusic.nextTrack()
                            } label: {
                                Image(systemName: "forward.fill")
                                    .font(.system(size: 32, weight: .semibold))
                                    .frame(width: 52, height: 52)
                                    .contentShape(Rectangle())
                            }
                        }
                        .foregroundStyle(Color.primary)
                        .buttonStyle(.plain)
                        .padding(.vertical, 4)
                    }

                    // Bottom bar: [Lyrics Toggle]  [Open Music]  [Up Next Queue]
                    HStack {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            withAnimation(.spring(response: 0.52, dampingFraction: 0.86)) {
                                showLyricsMode = true
                                showControls = true
                            }
                            resetControlsAutoHideTimer()
                        } label: {
                            Image(systemName: "quote.bubble")
                                .font(.system(size: 19, weight: .medium))
                                .foregroundStyle(Color.primary.opacity(0.88))
                                .frame(width: 48, height: 48)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)

                        Spacer()

                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            openMusicApp()
                        } label: {
                            ServiceBrandIcon(source: coordinator.selectedSource.playbackApp, size: 26)
                                .frame(width: 48, height: 48)
                                .contentShape(Circle())
                        }
                        .accessibilityLabel("前往 \(coordinator.selectedSource.playbackApp.rawValue)")
                        .buttonStyle(.plain)

                        Spacer()

                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            showQueueSheet = true
                        } label: {
                            Image(systemName: "list.bullet")
                                .font(.system(size: 19, weight: .medium))
                                .foregroundStyle(Color.primary.opacity(0.88))
                                .frame(width: 48, height: 48)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 14)
                }
                .padding(.horizontal, 26)
                .padding(.bottom, 18)
                .background {
                    // Provide contrast even when the cover extends under the title on small screens.
                    LinearGradient(stops: [
                        .init(color: .clear, location: 0),
                        .init(color: playerBase.opacity(0.84), location: 0.23),
                        .init(color: playerBase.opacity(0.42), location: 1)
                    ], startPoint: .top, endPoint: .bottom)
                        .padding(.top, -92)
                        .ignoresSafeArea(edges: .bottom)
                        .allowsHitTesting(false)
                }
            }
        }
    }

    private var openMusicMenuItem: some View {
        let app = coordinator.selectedSource.playbackApp
        return Button(action: openMusicApp) {
            Label("前往 \(app.rawValue)", image: app.iconAssetName)
        }
    }

    private func openMusicApp() {
        let urlString = coordinator.selectedSource.playbackApp == .spotify ? "spotify://" : "music://"
        if let url = URL(string: urlString) {
            UIApplication.shared.open(url)
        }
    }

    // MARK: - Apple Music Style Landscape Split-Screen (Matches Screenshots 2 & 3)
    private func landscapeBody(size: CGSize) -> some View {
        @Bindable var coord = coordinator
        let artSize = min(max(size.height - 40, 210), size.width * 0.40)

        return HStack(spacing: 30) {
            // Left Column: Large clean Apple Music square album cover (tap to open Apple Music)
            VStack {
                Spacer(minLength: 0)
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    openMusicApp()
                } label: {
                    albumThumbnail
                        .frame(width: artSize, height: artSize)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .shadow(color: .black.opacity(0.42), radius: 22, y: 10)
                }
                .buttonStyle(.plain)
                Spacer(minLength: 0)
            }
            .padding(.leading, 8)

            // Right Column: Header (Title/Artist + Rotate + `...`) | Full Lyrics | Tap-to-reveal Bottom Controls
            VStack(spacing: 0) {
                // Always-visible sleek Apple Music top row
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        AppleMusicMarqueeText(
                            text: coordinator.snapshot?.title ?? "等待播放音樂",
                            font: .system(size: 18, weight: .semibold),
                            color: Color.primary
                        )
                        AppleMusicMarqueeText(
                            text: coordinator.snapshot?.artist ?? coordinator.selectedSource.rawValue,
                            font: .system(size: 15, weight: .regular),
                            color: Color.primary.opacity(0.68)
                        )
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        toggleOrientation(currentlyLandscape: true)
                    } label: {
                        Image(systemName: "rectangle.portrait.rotate")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(Color.primary.opacity(0.90))
                            .frame(width: 42, height: 42)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)

                    Menu {
                        Button("切回直向模式", systemImage: "rectangle.portrait.rotate") {
                            toggleOrientation(currentlyLandscape: true)
                        }
                        Button("重新搜尋歌詞", systemImage: "arrow.clockwise") {
                            if let snap = coordinator.snapshot {
                                Task {
                                    await coordinator.manualSearch(title: snap.title, artist: snap.artist)
                                    if let first = coordinator.candidateLyrics.first {
                                        coordinator.selectCandidateLyric(first)
                                    }
                                }
                            }
                        }
                        Divider()
                        Button("歌詞提前 0.5 秒", systemImage: "backward.frame") {
                            coordinator.updateTrackOffset(coordinator.trackOffsetMs - 500)
                        }
                        Button("歌詞延後 0.5 秒", systemImage: "forward.frame") {
                            coordinator.updateTrackOffset(coordinator.trackOffsetMs + 500)
                        }
                        if coordinator.trackOffsetMs != 0 {
                            Button("重置歌詞時間（目前 \(Int(coordinator.trackOffsetMs))ms）", systemImage: "arrow.uturn.backward") {
                                coordinator.updateTrackOffset(0)
                            }
                        }
                        Divider()
                        Button("小字") { baseFontSize = 23 }
                        Button("標準") { baseFontSize = 28 }
                        Button("大字") { baseFontSize = 33 }
                        Divider()
                        openMusicMenuItem
                        Button("關閉提詞機", systemImage: "chevron.down") {
                            dismissLyrics(wasLandscape: true)
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(Color.primary.opacity(0.90))
                            .frame(width: 42, height: 42)
                            .contentShape(Circle())
                    }
                }
                .padding(.top, 2)
                .padding(.bottom, 6)

                // Lyrics canvas with tap-to-reveal auto-hiding floating control bar (Screenshot 3)
                ZStack(alignment: .bottom) {
                    lyricsScrollCanvas
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipped()
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if showControls {
                                hideControlsNow()
                            } else {
                                revealControlsAndScheduleHide()
                            }
                        }

                    if showControls {
                        VStack(spacing: 10) {
                            if let snap = coordinator.snapshot, snap.duration > 0 {
                                PlaybackProgressBar(
                                    snapshot: snap,
                                    onSeek: { targetTime in
                                        coordinator.seek(to: targetTime)
                                        resetControlsAutoHideTimer()
                                    }
                                )
                            }

                            HStack(spacing: 14) {
                                Button {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        coord.showTranslation.toggle()
                                    }
                                    resetControlsAutoHideTimer()
                                } label: {
                                    Image(systemName: "captions.bubble")
                                        .font(.system(size: 16, weight: .medium))
                                        .foregroundStyle(coord.showTranslation ? Color.primary : Color.primary.opacity(0.50))
                                        .frame(width: 44, height: 44)
                                        .contentShape(Circle())
                                }
                                .lfLiquidGlass(in: Circle())
                                .buttonStyle(.plain)

                                Spacer(minLength: 4)

                                if coordinator.selectedSource == .appleMusic {
                                    HStack(spacing: 10) {
                                        Button {
                                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                            coordinator.appleMusic.previousTrack()
                                            resetControlsAutoHideTimer()
                                        } label: {
                                            Image(systemName: "backward.fill")
                                                .font(.system(size: 18))
                                                .frame(width: 42, height: 44)
                                                .contentShape(Rectangle())
                                        }
                                        Button {
                                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                            coordinator.appleMusic.togglePlayPause()
                                            resetControlsAutoHideTimer()
                                        } label: {
                                            Image(systemName: coordinator.snapshot?.isPlaying == true ? "pause.fill" : "play.fill")
                                                .font(.system(size: 22))
                                                .frame(width: 46, height: 44)
                                                .contentShape(Rectangle())
                                        }
                                        Button {
                                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                            coordinator.appleMusic.nextTrack()
                                            resetControlsAutoHideTimer()
                                        } label: {
                                            Image(systemName: "forward.fill")
                                                .font(.system(size: 18))
                                                .frame(width: 42, height: 44)
                                                .contentShape(Rectangle())
                                        }
                                    }
                                    .foregroundStyle(Color.primary)
                                    .buttonStyle(.plain)
                                    .padding(.horizontal, 10)
                                    .frame(height: 44)
                                    .lfLiquidGlass(in: Capsule())
                                }

                                Spacer(minLength: 4)

                                Button {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    showQueueSheet = true
                                    resetControlsAutoHideTimer()
                                } label: {
                                    Image(systemName: "list.bullet")
                                        .font(.system(size: 17, weight: .medium))
                                        .foregroundStyle(Color.primary.opacity(0.92))
                                        .frame(width: 44, height: 44)
                                        .contentShape(Circle())
                                }
                                .lfLiquidGlass(in: Circle())
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.top, 10)
                        .padding(.bottom, 8)
                        .background(
                            LinearGradient(
                                colors: [.clear, playerBase.opacity(0.70), playerBase.opacity(0.92)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 6)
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

    // MARK: - Apple Music Jelly-Style Fluid Album-Art Backdrop
    private func albumColorBackdrop(size: CGSize) -> some View {
        AppleMusicJellyBackdrop(
            preBlurredArtwork: coordinator.blurredArtworkImage,
            palette: coordinator.artworkPalette,
            size: size,
            isPlaying: coordinator.snapshot?.isPlaying ?? false
        )
        // Keep the moving album colors, with a light veil behind dark lyrics.
        .overlay {
            if colorScheme == .light {
                LinearGradient(colors: [.white.opacity(0.78), .white.opacity(0.66), .white.opacity(0.88)],
                               startPoint: .top, endPoint: .bottom)
            }
        }
    }

    // MARK: - Immersive Scrolling Lyrics Canvas
    private var lyricsScrollCanvas: some View {
        Group {
            if let doc = coordinator.lyrics, !doc.lines.isEmpty {
                let totalOffsetMs = coordinator.trackOffsetMs + coordinator.effectiveGlobalAndRouteOffsetMs
                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        LazyVStack(alignment: .leading, spacing: 26) {
                            // Intro interlude: ONLY shown for real musical intros >= 5.0s (Apple Music / beautiful-lyrics rule)
                            if let firstLine = doc.lines.first,
                               firstLine.startTime >= 5.0,
                               let snap = coordinator.snapshot {
                                BeautifulInterludeSlot(
                                    snapshot: snap,
                                    offsetMs: totalOffsetMs,
                                    gapStart: 0.4,
                                    gapEnd: firstLine.startTime,
                                    isActiveSlot: coordinator.activeLineIndex == nil
                                )
                                .id(-1)
                            }

                            ForEach(Array(doc.lines.enumerated()), id: \.element.id) { idx, line in
                                BeautifulLyricRow(
                                    line: line,
                                    index: idx,
                                    activeIndex: coordinator.activeLineIndex,
                                    snapshot: coordinator.snapshot,
                                    offsetMs: totalOffsetMs,
                                    baseFontSize: baseFontSize,
                                    showTranslation: coordinator.showTranslation,
                                    isBrowsing: isUserScrollingLyrics,
                                    disableWordByWord: coordinator.disableWordByWord,
                                    convertToTraditional: coordinator.convertSimplifiedToTraditional
                                )
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    scrollIdleTask?.cancel()
                                    scrollIdleTask = nil
                                    withAnimation(.spring(duration: 0.45, bounce: 0.0)) {
                                        isUserScrollingLyrics = false
                                    }
                                    coordinator.seek(to: line.startTime)
                                }
                                .id(idx)

                                // Instrumental interlude slot: ONLY for real musical gaps >= 5.0s after vocal ends
                                if idx + 1 < doc.lines.count, let snap = coordinator.snapshot {
                                    let nextStart = doc.lines[idx + 1].startTime
                                    let vocalEnd = Self.estimatedVocalEnd(for: line, nextStart: nextStart)
                                    let pureInstrumentalGap = nextStart - vocalEnd
                                    if pureInstrumentalGap >= 5.0 {
                                        BeautifulInterludeSlot(
                                            snapshot: snap,
                                            offsetMs: totalOffsetMs,
                                            gapStart: vocalEnd + 0.35,
                                            gapEnd: nextStart,
                                            isActiveSlot: coordinator.activeLineIndex == idx
                                        )
                                    }
                                }
                            }

                            // Apple Music-style Song Credits & Up Next Footer
                            lyricsFooterSection
                        }
                        .padding(.horizontal, 22)
                        .padding(.top, 36)
                        .padding(.bottom, 160)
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
                            proxy.scrollTo(idx, anchor: UnitPoint(x: 0.5, y: 0.14))
                        } else {
                            let hasIntro = (doc.lines.first?.startTime ?? 0) >= 5.0
                            proxy.scrollTo(hasIntro ? -1 : 0, anchor: .top)
                        }
                    }
                    .task(id: doc.id) {
                        scrollIdleTask?.cancel()
                        scrollIdleTask = nil
                        isUserScrollingLyrics = false
                        let hasIntro = (doc.lines.first?.startTime ?? 0) >= 5.0
                        coordinator.forceSyncNow()
                        if let idx = coordinator.activeLineIndex {
                            proxy.scrollTo(idx, anchor: UnitPoint(x: 0.5, y: 0.14))
                        } else {
                            proxy.scrollTo(hasIntro ? -1 : 0, anchor: .top)
                        }
                        try? await Task.sleep(nanoseconds: 90_000_000)
                        coordinator.forceSyncNow()
                        if let idx = coordinator.activeLineIndex {
                            proxy.scrollTo(idx, anchor: UnitPoint(x: 0.5, y: 0.14))
                        } else {
                            proxy.scrollTo(hasIntro ? -1 : 0, anchor: .top)
                        }
                    }
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 8)
                            .onChanged { value in
                                guard abs(value.translation.height) > abs(value.translation.width) else { return }
                                if !isUserScrollingLyrics {
                                    withAnimation(.easeOut(duration: 0.22)) {
                                        isUserScrollingLyrics = true
                                    }
                                }
                                // Always reschedule return timer in onChanged so cancelled drags NEVER freeze auto-scroll
                                scrollIdleTask?.cancel()
                                scrollIdleTask = Task {
                                    try? await Task.sleep(nanoseconds: 3_200_000_000)
                                    guard !Task.isCancelled else { return }
                                    await MainActor.run {
                                        withAnimation(.spring(duration: 0.56, bounce: 0.02)) {
                                            isUserScrollingLyrics = false
                                            if let idx = coordinator.activeLineIndex {
                                                proxy.scrollTo(idx, anchor: UnitPoint(x: 0.5, y: 0.14))
                                            }
                                        }
                                    }
                                }
                            }
                            .onEnded { _ in
                                scrollIdleTask?.cancel()
                                scrollIdleTask = Task {
                                    try? await Task.sleep(nanoseconds: 2_800_000_000)
                                    guard !Task.isCancelled else { return }
                                    await MainActor.run {
                                        withAnimation(.spring(duration: 0.56, bounce: 0.02)) {
                                            isUserScrollingLyrics = false
                                            if let idx = coordinator.activeLineIndex {
                                                proxy.scrollTo(idx, anchor: UnitPoint(x: 0.5, y: 0.14))
                                            }
                                        }
                                    }
                                }
                            }
                    )
                    .onChange(of: coordinator.activeLineIndex) { _, newIdx in
                        if let newIdx, !isUserScrollingLyrics {
                            // Critically damped spring (bounce: 0) eliminates any weird vertical jitter/rebound
                            withAnimation(.spring(duration: 0.56, bounce: 0.02)) {
                                proxy.scrollTo(newIdx, anchor: UnitPoint(x: 0.5, y: 0.14))
                            }
                        }
                    }
                }
            } else {
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: coordinator.isMarkedInstrumental ? "waveform" : "text.alignleft")
                        .font(.system(size: 32, weight: .light))
                        .foregroundStyle(Color.primary.opacity(0.45))
                    Text(coordinator.isMarkedInstrumental ? "純音樂欣賞中" : "尚無可顯示的同步歌詞")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Color.primary.opacity(0.65))
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: - Apple Music Style Credits & Up Next Footer
    @ViewBuilder
    private var lyricsFooterSection: some View {
        let credits = coordinator.trackCredits
        let composers = credits?.formattedComposers
        let album = credits?.album?.trimmingCharacters(in: .whitespacesAndNewlines)
        let year = credits?.releaseYear
        let upNext = coordinator.upNextTrack

        if composers != nil || (album != nil && !(album?.isEmpty ?? true)) || upNext != nil {
            VStack(alignment: .leading, spacing: 18) {
                // Production / Songwriter Credits (matches Apple Music bottom credits style)
                VStack(alignment: .leading, spacing: 6) {
                    if let composers {
                        Text("創作者：\(composers)")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(Color.primary.opacity(0.50))
                            .lineSpacing(4)
                    } else if let artist = coordinator.snapshot?.artist, !artist.isEmpty {
                        Text("演出者：\(artist)")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(Color.primary.opacity(0.50))
                            .lineSpacing(4)
                    }

                    if let album, !album.isEmpty {
                        let metaLine = year != nil ? "專輯：\(album)（\(year!)）" : "專輯：\(album)"
                        Text(metaLine)
                            .font(.system(size: 13, weight: .regular))
                            .foregroundStyle(Color.primary.opacity(0.38))
                            .lineLimit(2)
                    }
                }

                // Up Next Preview Card (tap to skip immediately)
                if coordinator.selectedSource == .appleMusic {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("接下來播放")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.primary.opacity(0.48))

                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            coordinator.appleMusic.nextTrack()
                        } label: {
                            HStack(spacing: 12) {
                                if let data = upNext?.artworkData, let img = UIImage(data: data) {
                                    Image(uiImage: img)
                                        .resizable()
                                        .aspectRatio(contentMode: .fill)
                                        .frame(width: 40, height: 40)
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                } else if let url = upNext?.artworkURL {
                                    AsyncImage(url: url) { image in
                                        image.resizable().aspectRatio(contentMode: .fill)
                                    } placeholder: {
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(Color.primary.opacity(0.14))
                                    }
                                    .frame(width: 40, height: 40)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                } else {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(Color.primary.opacity(0.14))
                                        Image(systemName: "music.note")
                                            .font(.system(size: 15))
                                            .foregroundStyle(Color.primary.opacity(0.75))
                                    }
                                    .frame(width: 40, height: 40)
                                }

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(upNext?.title ?? "切換至下一首歌曲")
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(Color.primary.opacity(0.92))
                                        .lineLimit(1)
                                    Text((upNext?.artist.isEmpty == false) ? (upNext?.artist ?? "") : "由 Apple Music 待播清單接續")
                                        .font(.system(size: 12, weight: .regular))
                                        .foregroundStyle(Color.primary.opacity(0.62))
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)

                                Image(systemName: "forward.fill")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(Color.primary.opacity(0.60))
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .lfLiquidGlass(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.top, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private static func estimatedVocalEnd(for line: LyricLine, nextStart: TimeInterval) -> TimeInterval {
        if let lastWordEnd = line.words.last?.endTime {
            return min(nextStart, lastWordEnd)
        }
        // Conservative vocal duration estimate so normal singing pauses NEVER trigger false interlude dots
        let estDur = min(5.5, max(2.6, Double(line.text.count) * 0.11))
        return min(nextStart, line.startTime + estDur)
    }

    // MARK: - Auto-Hiding Liquid Glass Bottom Controls (Track Header stays permanently at top)
    private var bottomControlDock: some View {
        @Bindable var coord = coordinator
        return VStack(spacing: 12) {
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
                        resetControlsAutoHideTimer()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "shuffle")
                                .font(.system(size: 14, weight: .semibold))
                            Text("隨機播放")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundStyle(coordinator.isShuffleEnabled ? LFDesign.inverseLabel : Color.primary.opacity(0.90))
                        .frame(maxWidth: .infinity)
                        .frame(height: 42)
                        .background(
                            coordinator.isShuffleEnabled
                                ? AnyShapeStyle(Color.primary.opacity(0.88))
                                : AnyShapeStyle(Color.clear),
                            in: Capsule()
                        )
                        .contentShape(Capsule())
                    }
                    .lfLiquidGlass(in: Capsule())
                    .buttonStyle(.plain)

                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) {
                            coordinator.cycleRepeatMode()
                        }
                        resetControlsAutoHideTimer()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: coordinator.repeatMode == .one ? "repeat.1" : "repeat")
                                .font(.system(size: 14, weight: .semibold))
                            Text(coordinator.repeatMode == .one ? "單曲重複" : (coordinator.repeatMode == .all ? "列表重複" : "重複播放"))
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundStyle(coordinator.repeatMode != .off ? LFDesign.inverseLabel : Color.primary.opacity(0.90))
                        .frame(maxWidth: .infinity)
                        .frame(height: 42)
                        .background(
                            coordinator.repeatMode != .off
                                ? AnyShapeStyle(Color.primary.opacity(0.88))
                                : AnyShapeStyle(Color.clear),
                            in: Capsule()
                        )
                        .contentShape(Capsule())
                    }
                    .lfLiquidGlass(in: Capsule())
                    .buttonStyle(.plain)
                }
            }

            // Separated Liquid Glass Control Row: [Translation]  [Prev | Play/Pause | Next]  [Rotate to Landscape]
            HStack(spacing: 14) {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    controlsAutoHideTask?.cancel()
                    controlsAutoHideTask = nil
                    withAnimation(.spring(response: 0.52, dampingFraction: 0.86)) {
                        showLyricsMode.toggle()
                        showControls = true
                    }
                    if showLyricsMode {
                        resetControlsAutoHideTimer()
                    }
                } label: {
                    Image(systemName: showLyricsMode ? "quote.bubble.fill" : "quote.bubble")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(showLyricsMode ? LFDesign.inverseLabel : Color.primary.opacity(0.90))
                        .frame(width: 48, height: 48)
                        .background(
                            showLyricsMode ? AnyShapeStyle(Color.primary.opacity(0.90)) : AnyShapeStyle(Color.clear),
                            in: Circle()
                        )
                        .contentShape(Circle())
                }
                .lfLiquidGlass(in: Circle())
                .buttonStyle(.plain)

                Spacer(minLength: 4)

                if coordinator.selectedSource == .appleMusic {
                    HStack(spacing: 12) {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            coordinator.appleMusic.previousTrack()
                            resetControlsAutoHideTimer()
                        } label: {
                            Image(systemName: "backward.fill")
                                .font(.system(size: 19))
                                .frame(width: 44, height: 48)
                                .contentShape(Rectangle())
                        }
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            coordinator.appleMusic.togglePlayPause()
                            resetControlsAutoHideTimer()
                        } label: {
                            Image(systemName: coordinator.snapshot?.isPlaying == true ? "pause.fill" : "play.fill")
                                .font(.system(size: 24))
                                .frame(width: 48, height: 48)
                                .contentShape(Rectangle())
                        }
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            coordinator.appleMusic.nextTrack()
                            resetControlsAutoHideTimer()
                        } label: {
                            Image(systemName: "forward.fill")
                                .font(.system(size: 19))
                                .frame(width: 44, height: 48)
                                .contentShape(Rectangle())
                        }
                    }
                    .foregroundStyle(Color.primary)
                    .buttonStyle(.plain)
                    .padding(.horizontal, 12)
                    .frame(height: 48)
                    .lfLiquidGlass(in: Capsule())
                }

                Spacer(minLength: 4)

                // Apple Music-style Up Next Queue button (bottom right)
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    showQueueSheet = true
                    resetControlsAutoHideTimer()
                } label: {
                    Image(systemName: "list.bullet")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(Color.primary.opacity(0.92))
                        .frame(width: 48, height: 48)
                        .contentShape(Circle())
                }
                .lfLiquidGlass(in: Circle())
                .buttonStyle(.plain)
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
                .fill(Color.primary.opacity(0.14))
            Image(systemName: "music.note")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(Color.primary.opacity(0.8))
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
    let isBrowsing: Bool
    let disableWordByWord: Bool
    let convertToTraditional: Bool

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
        if isBrowsing {
            return isActive ? 1.0 : 0.78
        }
        if isActive { return 1.0 }
        if signedDistance < 0 {
            return absDistance == 1 ? 0.28 : 0.15
        }
        switch absDistance {
        case 1: return 0.60
        case 2: return 0.42
        case 3: return 0.28
        default: return 0.16
        }
    }

    private var targetBlur: CGFloat {
        if isBrowsing { return 0 }
        if isActive { return 0 }
        if signedDistance < 0 {
            return absDistance == 1 ? 2.2 : 4.0
        }
        switch absDistance {
        case 1: return 1.2
        case 2: return 2.5
        case 3: return 3.8
        default: return 5.0
        }
    }

    private var targetScale: CGFloat {
        if isBrowsing { return 1.0 }
        if isActive { return 1.0 }
        switch absDistance {
        case 1: return 0.955
        case 2: return 0.935
        default: return 0.915
        }
    }

    private var cascadeDelay: Double {
        if isActive { return 0 }
        // Staggered waterfall delay matching Apple Music's liquid lyric wave
        return min(Double(absDistance) * 0.044, 0.22)
    }

    private var targetOffsetY: CGFloat {
        if isBrowsing { return 0 }
        if isActive { return 0 }
        if signedDistance < 0 { return -5 }
        return min(CGFloat(absDistance) * 2.5, 9.0)
    }

    var body: some View {
        let fontSize = isBackgroundVocal ? baseFontSize * 0.78 : baseFontSize
        let rowAlignment: HorizontalAlignment = isBackgroundVocal ? .trailing : .leading
        let textAlignment: TextAlignment = isBackgroundVocal ? .trailing : .leading

        VStack(alignment: rowAlignment, spacing: 6) {
            if isActive, !disableWordByWord, !line.words.isEmpty, let snapshot {
                // Exact syllable-level sweep ONLY when the lyric source provides real word timestamps
                TimelineView(.animation(paused: !snapshot.isPlaying)) { timeline in
                    let pos = snapshot.currentPosition(at: timeline.date, offsetMs: offsetMs)
                    AppleMusicSweepText(
                        line: line,
                        currentPosition: pos,
                        fontSize: fontSize,
                        textAlignment: textAlignment
                    )
                }
            } else {
                Text(convertToTraditional ? LyricTranslator.toTraditionalChinese(line.text) : line.text)
                    .font(.system(size: fontSize, weight: .heavy))
                    .tracking(-0.55)
                    .foregroundStyle(Color.primary.opacity(targetOpacity))
                    .multilineTextAlignment(textAlignment)
                    .lineSpacing(2.5)
                    .shadow(color: LFDesign.inverseLabel.opacity(isActive ? 0.34 : 0.16), radius: isActive ? 8 : 3, y: 2)
            }

            if showTranslation, let trans = line.translatedText, !trans.isEmpty {
                Text(convertToTraditional ? LyricTranslator.toTraditionalChinese(trans) : trans)
                    .font(.system(size: max(15, fontSize * 0.54), weight: .semibold))
                    .foregroundStyle(Color.primary.opacity(isActive ? 0.90 : targetOpacity * 0.85))
                    .multilineTextAlignment(textAlignment)
                    .lineSpacing(2.0)
                    .shadow(color: LFDesign.inverseLabel.opacity(isActive ? 0.28 : 0.12), radius: 4, y: 1)
            }
        }
        .frame(maxWidth: .infinity, alignment: isBackgroundVocal ? .trailing : .leading)
        .scaleEffect(targetScale, anchor: isBackgroundVocal ? .trailing : .leading)
        .offset(y: targetOffsetY)
        .blur(radius: targetBlur)
        .animation(.spring(duration: 0.44, bounce: 0.05).delay(cascadeDelay), value: activeIndex)
        .animation(.easeOut(duration: 0.24), value: isBrowsing)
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
            // Smooth speech/vocal-cadence weighted sweep when only line timestamps are available:
            // adapts duration to lyric length & adds subtle breathing hesitation across spaces/punctuation.
            let rawDur = max(0.9, line.endTime - line.startTime)
            let charBasedCap = max(1.6, Double(line.text.count) * 0.16)
            let effectiveDur = min(rawDur * 0.86, max(1.0, charBasedCap))
            let t = min(1.0, max(0.0, (currentPosition - line.startTime) / effectiveDur))
            // Subtle sinusoidal phrasing ripple mimics natural syllable cadence
            let smooth = t * t * (3.0 - 2.0 * t)
            let cadence = 0.03 * sin(t * .pi * 3.0) * (1.0 - t)
            return min(1.0, max(0.0, smooth + cadence))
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
                .foregroundColor(Color.primary.opacity(opacity))
        }
        .font(.system(size: fontSize, weight: .bold))
        .tracking(-0.35)
        .multilineTextAlignment(textAlignment)
        .lineSpacing(3.5)
        .shadow(color: Color.white.opacity(0.24), radius: 10)
    }
}

// MARK: - Apple Music 3-Dot Instrumental Interlude (Staggered Fill, Breathing Wave & Vanish Exit)
private struct BeautifulInterludeSlot: View {
    let snapshot: PlaybackSnapshot
    let offsetMs: Double
    let gapStart: TimeInterval
    let gapEnd: TimeInterval
    let isActiveSlot: Bool

    var body: some View {
        if isActiveSlot {
            TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
                let now = timeline.date.timeIntervalSinceReferenceDate
                let pos = snapshot.currentPosition(at: timeline.date, offsetMs: offsetMs)
                let totalGap = max(1.0, gapEnd - gapStart)
                let elapsed = pos - gapStart
                let remaining = gapEnd - pos
                let clampedP = min(1.0, max(0.0, elapsed / totalGap))

                // Container envelope: expand in smoothly over 0.48s, collapse over final 0.48s
                let enterEnv = min(1.0, max(0.0, elapsed / 0.48))
                let collapseEnv = min(1.0, max(0.0, remaining / 0.48))
                let rawEnv = min(enterEnv, collapseEnv)
                let smoothEnv = rawEnv * rawEnv * (3.0 - 2.0 * rawEnv)

                // Vanish phase begins 0.62s before the next lyric enters
                let exitWindow: Double = 0.62
                let exitProgress = remaining < exitWindow
                    ? min(1.0, max(0.0, (exitWindow - remaining) / exitWindow))
                    : 0.0

                HStack(spacing: 10) {
                    ForEach(0..<3, id: \.self) { dotIdx in
                        let idx = Double(dotIdx)

                        // Sequential left-to-right fill across the interlude duration
                        let segStart = idx / 3.0
                        let segEnd = (idx + 1.0) / 3.0
                        let local = min(1.0, max(0.0, (clampedP - segStart) / (segEnd - segStart)))
                        let litCurve = local * local * (3.0 - 2.0 * local)

                        // Staggered entrance (emil-style ease-out from 0.62 -> 1.0)
                        let dotEnterT = min(1.0, max(0.0, (elapsed - idx * 0.06) / 0.36))
                        let dotEnterEase = 1.0 - pow(1.0 - dotEnterT, 3.0)

                        // Subtle organic breathing wave matching Apple Music interlude dots
                        let breath = 0.048 * sin(now * 2.8 - idx * 0.72)

                        // Signature Apple Music vanish animation: subtle anticipation swell,
                        // then staggered shrink + upward drift + fade out
                        let staggerShift = idx * 0.11
                        let dotExitT = exitProgress > 0
                            ? min(1.0, max(0.0, (exitProgress - staggerShift) / max(0.25, 1.0 - staggerShift)))
                            : 0.0
                        let exitSwell = dotExitT > 0 && dotExitT < 0.25
                            ? sin((dotExitT / 0.25) * .pi) * 0.09
                            : 0.0
                        let exitShrink = dotExitT >= 0.22
                            ? pow((dotExitT - 0.22) / 0.78, 2.0)
                            : 0.0

                        let baseScale: Double = 0.84 + 0.22 * litCurve + breath
                        let enterScale: Double = 0.62 + 0.38 * dotEnterEase
                        let exitScale: Double = (1.0 + exitSwell) * (1.0 - 0.68 * exitShrink)
                        let finalScale = CGFloat(max(0.18, baseScale * enterScale * exitScale))

                        let enterOffsetY: Double = 3.0 * (1.0 - dotEnterEase)
                        let activeFloatY: Double = -2.0 * sin(local * .pi)
                        let exitOffsetY: Double = -6.5 * exitShrink
                        let finalOffsetY = CGFloat(enterOffsetY + activeFloatY + exitOffsetY)

                        let baseOpacity: Double = 0.30 + 0.70 * litCurve
                        let finalOpacity = max(0.0, min(1.0, baseOpacity * dotEnterEase * (1.0 - exitShrink)))
                        let glowRadius = CGFloat(8.0 * litCurve * (1.0 - exitShrink))

                        Circle()
                            .fill(Color.primary.opacity(finalOpacity))
                            .frame(width: 11.5, height: 11.5)
                            .scaleEffect(finalScale)
                            .offset(y: finalOffsetY)
                            .shadow(color: Color.white.opacity(0.60 * litCurve * (1.0 - exitShrink)), radius: glowRadius)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: 30 * CGFloat(smoothEnv))
                .opacity(smoothEnv)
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
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in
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
                            .fill(Color.primary.opacity(0.24))
                            .frame(height: isDragging ? 7 : 5)

                        Capsule()
                            .fill(Color.primary.opacity(0.92))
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
                .frame(height: 28)

                HStack {
                    Text(Self.formatTime(shownElapsed))
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(Color.primary.opacity(0.75))
                    Spacer()
                    Text("-\(Self.formatTime(shownRemaining))")
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(Color.primary.opacity(0.75))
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

// MARK: - High-Contrast Apple Music Jelly Backdrop (Deep Shadows + Luminous Pulsing Highlights)
private struct AppleMusicJellyBackdrop: View {
    let preBlurredArtwork: UIImage?
    let palette: ArtworkPalette
    let size: CGSize
    let isPlaying: Bool

    var body: some View {
        // ZERO per-frame .blur() calls! Native Metal MeshGradient + pure GPU transforms on pre-baked 96x96 texture.
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !isPlaying)) { timeline in
            let now = timeline.date.timeIntervalSinceReferenceDate
            let t = now * 0.62
            let w = max(1, size.width)
            let h = max(1, size.height)
            // Multi-harmonic beat-kick envelope (~115 BPM thump + slower 2-beat breathing swell)
            let beatPhase = now * 1.92
            let kick = pow(max(0.0, sin(beatPhase * .pi)), 5.0)
            let subSwell = 0.5 + 0.5 * sin(beatPhase * .pi * 0.5)
            let pulse = 0.68 * kick + 0.32 * subSwell

            ZStack {
                if #available(iOS 18.0, *) {
                    let p1x = Float(0.48 + 0.28 * sin(t * 0.72))
                    let p3y = Float(0.45 + 0.28 * cos(t * 0.64))
                    let p4x = Float(0.50 + 0.30 * sin(t * 0.90))
                    let p4y = Float(0.46 + 0.26 * cos(t * 0.78))
                    let p5y = Float(0.55 - 0.28 * sin(t * 0.68))
                    let p7x = Float(0.52 - 0.28 * cos(t * 0.58))

                    MeshGradient(
                        width: 3,
                        height: 3,
                        points: [
                            SIMD2<Float>(0.0, 0.0), SIMD2<Float>(p1x, 0.0), SIMD2<Float>(1.0, 0.0),
                            SIMD2<Float>(0.0, p3y), SIMD2<Float>(p4x, p4y), SIMD2<Float>(1.0, p5y),
                            SIMD2<Float>(0.0, 1.0), SIMD2<Float>(p7x, 1.0), SIMD2<Float>(1.0, 1.0)
                        ],
                        colors: [
                            palette.base, palette.accent.opacity(0.85), palette.secondary,
                            palette.primary, palette.accent, palette.base,
                            palette.base, palette.secondary, palette.base
                        ],
                        smoothsColors: true
                    )
                    Color.black.opacity(0.28)
                } else {
                    LinearGradient(
                        colors: [palette.accent, palette.primary, palette.base],
                        startPoint: UnitPoint(x: 0.5 + 0.35 * sin(t * 0.55), y: 0.0),
                        endPoint: UnitPoint(x: 0.5 + 0.35 * cos(t * 0.45), y: 1.0)
                    )
                }

                // Counter-rotating high-contrast pre-blurred artwork lobes (deep darks + bright highlights)
                if let preBlurred = preBlurredArtwork {
                    Image(uiImage: preBlurred)
                        .resizable()
                        .interpolation(.medium)
                        .scaledToFill()
                        .frame(width: w, height: h)
                        .scaleEffect(x: 1.42 + 0.16 * sin(t * 0.68) + 0.11 * pulse,
                                     y: 1.42 + 0.16 * cos(t * 0.56) + 0.11 * pulse)
                        .rotationEffect(.degrees(t * 8.0))
                        .offset(x: w * 0.10 * sin(t * 0.52), y: h * 0.08 * cos(t * 0.44))
                        .opacity(0.50 + 0.14 * pulse)
                        .blendMode(.hardLight)

                    Image(uiImage: preBlurred)
                        .resizable()
                        .interpolation(.medium)
                        .scaledToFill()
                        .frame(width: w, height: h)
                        .scaleEffect(x: 1.56 + 0.18 * cos(t * 0.54),
                                     y: 1.56 + 0.18 * sin(t * 0.66))
                        .rotationEffect(.degrees(-t * 6.0 + 110.0))
                        .offset(x: -w * 0.11 * cos(t * 0.46), y: -h * 0.08 * sin(t * 0.53))
                        .opacity(0.30 + 0.10 * (1.0 - pulse))
                        .blendMode(.screen)
                }

                // Drifting bright radial glow orb + deep shadow vignette for authentic Apple Music depth
                RadialGradient(
                    colors: [
                        palette.accent.opacity(0.40 + 0.28 * pulse),
                        .clear
                    ],
                    center: UnitPoint(
                        x: 0.5 + 0.36 * sin(t * 0.58),
                        y: 0.34 + 0.24 * cos(t * 0.49)
                    ),
                    startRadius: 20,
                    endRadius: max(w, h) * (0.46 + 0.13 * pulse)
                )
                .blendMode(.screen)

                // Strong lower shadow depth so active lyrics pop sharply like Apple Music
                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(0.16), location: 0.0),
                        .init(color: .black.opacity(0.06), location: 0.38),
                        .init(color: .black.opacity(0.36), location: 0.78),
                        .init(color: .black.opacity(0.52), location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .animation(.easeInOut(duration: 0.9), value: palette)
        }
    }
}


// MARK: - Apple Music Seamless Edge-Faded Marquee Text (~30 pt/s, 2.6s hold)
private struct AppleMusicMarqueeText: View {
    let text: String
    let font: Font
    let color: Color

    @State private var textWidth: CGFloat = 0
    @State private var containerWidth: CGFloat = 0
    @State private var startDate: Date = Date()

    private let spacing: CGFloat = 38
    private let speed: Double = 32.0        // Apple Music average cruising speed (pt/sec)
    private let pauseDuration: Double = 2.6 // Initial & loop pause (seconds)

    /// C1-continuous velocity profile: smooth gentle start (10%), steady cruise (62%),
    /// and extended soft deceleration (28%) so the title glides slowly to a stop.
    private static func marqueeProgress(_ rawU: Double) -> Double {
        let u = min(1.0, max(0.0, rawU))
        let a = 0.10 // acceleration fraction
        let d = 0.28 // slow deceleration fraction before stopping
        let vmax = 1.0 / (1.0 - 0.5 * (a + d))

        if u < a {
            return vmax * (0.5 * u - (a / (2.0 * .pi)) * sin(.pi * u / a))
        } else if u <= 1.0 - d {
            let sA = vmax * 0.5 * a
            return sA + vmax * (u - a)
        } else {
            let t = u - (1.0 - d)
            let sCruiseEnd = vmax * (0.5 * a + (1.0 - a - d))
            return sCruiseEnd + vmax * (0.5 * t + (d / (2.0 * .pi)) * sin(.pi * t / d))
        }
    }

    private var needsScroll: Bool {
        textWidth > containerWidth + 2 && containerWidth > 0
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            Group {
                if needsScroll {
                    let distance = Double(textWidth + spacing)
                    let scrollDuration = distance / speed
                    let cycle = pauseDuration + scrollDuration

                    TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
                        let elapsed = max(0, timeline.date.timeIntervalSince(startDate))
                        let phase = elapsed.truncatingRemainder(dividingBy: cycle)
                        let offsetX: CGFloat = phase < pauseDuration
                            ? 0
                            : -CGFloat(Self.marqueeProgress((phase - pauseDuration) / max(0.001, scrollDuration)) * distance)

                        HStack(spacing: spacing) {
                            Text(text)
                                .font(font)
                                .foregroundStyle(color)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                            Text(text)
                                .font(font)
                                .foregroundStyle(color)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .offset(x: offsetX)
                    }
                    .frame(width: w, alignment: .leading)
                    .clipped()
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: .black, location: 0.03),
                                .init(color: .black, location: 0.88),
                                .init(color: .clear, location: 1.0)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                } else {
                    Text(text)
                        .font(font)
                        .foregroundStyle(color)
                        .lineLimit(1)
                        .frame(width: w, alignment: .leading)
                }
            }
            .onAppear {
                containerWidth = w
                startDate = Date()
            }
            .onChange(of: geo.size.width) { _, newW in
                containerWidth = newW
            }
        }
        .frame(height: 22)
        .background(
            Text(text)
                .font(font)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .hidden()
                .background(
                    GeometryReader { textGeo in
                        Color.clear
                            .onAppear {
                                textWidth = textGeo.size.width
                            }
                            .onChange(of: text) { _, _ in
                                textWidth = textGeo.size.width
                                startDate = Date()
                            }
                            .onChange(of: textGeo.size.width) { _, newTW in
                                textWidth = newTW
                            }
                    }
                )
        )
    }
}


// MARK: - Apple Music Style "繼續播放" Queue Sheet (Matches Screenshot 2)
private struct AppleMusicQueueSheet: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.colorScheme) private var colorScheme

    private var playerBase: Color {
        colorScheme == .dark ? coordinator.artworkPalette.base : LFDesign.canvas
    }

    @Environment(\.dismiss) private var dismiss
    let openMusicApp: () -> Void
    let toggleLandscape: () -> Void

    var body: some View {
        ZStack {
            playerBase
                .ignoresSafeArea()
            LinearGradient(
                colors: [coordinator.artworkPalette.primary.opacity(colorScheme == .dark ? 0.35 : 0.18), playerBase],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 18) {
                // Header: Current track + Shuffle & Repeat pills
                HStack(spacing: 12) {
                    if let img = coordinator.artworkImage {
                        Image(uiImage: img)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 52, height: 52)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    } else {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.primary.opacity(0.14))
                            .frame(width: 52, height: 52)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(coordinator.snapshot?.title ?? "等待播放音樂")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Color.primary)
                            .lineLimit(1)
                        Text(coordinator.snapshot?.artist ?? coordinator.selectedSource.rawValue)
                            .font(.system(size: 14, weight: .regular))
                            .foregroundStyle(Color.primary.opacity(0.68))
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Button {
                        toggleLandscape()
                    } label: {
                        Image(systemName: "rectangle.landscape.rotate")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Color.primary.opacity(0.88))
                            .frame(width: 38, height: 38)
                            .contentShape(Circle())
                    }
                    .lfLiquidGlass(in: Circle())
                    .buttonStyle(.plain)
                }

                // Apple Music Shuffle & Repeat Capsule Row
                if coordinator.selectedSource == .appleMusic {
                    HStack(spacing: 10) {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            coordinator.toggleShuffle()
                        } label: {
                            Image(systemName: "shuffle")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(coordinator.isShuffleEnabled ? LFDesign.inverseLabel : Color.primary.opacity(0.90))
                                .frame(maxWidth: .infinity, minHeight: 38)
                                .background(
                                    coordinator.isShuffleEnabled ? AnyShapeStyle(Color.primary.opacity(0.88)) : AnyShapeStyle(Color.primary.opacity(0.12)),
                                    in: Capsule()
                                )
                        }
                        .buttonStyle(.plain)

                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            coordinator.cycleRepeatMode()
                        } label: {
                            Image(systemName: coordinator.repeatMode == .one ? "repeat.1" : "repeat")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(coordinator.repeatMode != .off ? LFDesign.inverseLabel : Color.primary.opacity(0.90))
                                .frame(maxWidth: .infinity, minHeight: 38)
                                .background(
                                    coordinator.repeatMode != .off ? AnyShapeStyle(Color.primary.opacity(0.88)) : AnyShapeStyle(Color.primary.opacity(0.12)),
                                    in: Capsule()
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("繼續播放")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Color.primary)
                    if let album = coordinator.trackCredits?.album, !album.isEmpty {
                        Text("來自：\(album)")
                            .font(.system(size: 13, weight: .regular))
                            .foregroundStyle(Color.primary.opacity(0.58))
                            .lineLimit(1)
                    }
                }

                if coordinator.upNextQueue.isEmpty {
                    VStack(spacing: 14) {
                        let app = coordinator.selectedSource.playbackApp
                        Spacer(minLength: 10)
                        Text(app == .appleMusic && coordinator.isShuffleEnabled
                             ? "隨機播放模式下，Apple 系統限制第三方 App 讀取即時待播清單。"
                             : "目前無法取得後續曲目，點擊下方可開啟 \(app.rawValue) 查看完整序列。")
                            .font(.system(size: 14))
                            .foregroundStyle(Color.primary.opacity(0.68))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 12)

                        Button {
                            dismiss()
                            openMusicApp()
                        } label: {
                            Label {
                                Text("前往 \(app.rawValue) 查看序列")
                            } icon: {
                                ServiceBrandIcon(source: app, size: 20)
                            }
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(Color.primary)
                                .padding(.horizontal, 20)
                                .padding(.vertical, 12)
                                .lfLiquidGlass(in: Capsule())
                        }
                        .buttonStyle(.plain)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity)
                } else {
                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: 12) {
                            ForEach(Array(coordinator.upNextQueue.enumerated()), id: \.offset) { idx, item in
                                HStack(spacing: 12) {
                                    if let data = item.artworkData, let img = UIImage(data: data) {
                                        Image(uiImage: img)
                                            .resizable()
                                            .aspectRatio(contentMode: .fill)
                                            .frame(width: 44, height: 44)
                                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    } else if let url = item.artworkURL {
                                        AsyncImage(url: url) { image in
                                            image.resizable().aspectRatio(contentMode: .fill)
                                        } placeholder: {
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .fill(Color.primary.opacity(0.14))
                                        }
                                        .frame(width: 44, height: 44)
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    } else {
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(Color.primary.opacity(0.14))
                                            .frame(width: 44, height: 44)
                                    }

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.title)
                                            .font(.system(size: 15, weight: .medium))
                                            .foregroundStyle(Color.primary.opacity(0.94))
                                            .lineLimit(1)
                                        if !item.artist.isEmpty {
                                            Text(item.artist)
                                                .font(.system(size: 13, weight: .regular))
                                                .foregroundStyle(Color.primary.opacity(0.60))
                                                .lineLimit(1)
                                        }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)

                                    Image(systemName: "line.3.horizontal")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundStyle(Color.primary.opacity(0.35))
                                }
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    if idx == 0 {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        coordinator.appleMusic.nextTrack()
                                    }
                                }
                            }
                        }
                        .padding(.bottom, 16)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 22)
        }
    }
}

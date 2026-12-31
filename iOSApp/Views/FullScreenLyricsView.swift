import AVFoundation
import AVKit
import MediaPlayer
import SwiftUI
import UIKit

private struct PlayerHiddenKey: EnvironmentKey {
    static let defaultValue = false
}

private extension EnvironmentValues {
    var playerLayerHidden: Bool {
        get { self[PlayerHiddenKey.self] }
        set { self[PlayerHiddenKey.self] = newValue }
    }
}

@Observable private final class PlayerPull {
    var distance: CGFloat = 0
}

// Only the outer transform reads the continuous drag value.
private struct PlayerPullTransform: ViewModifier {
    let pull: PlayerPull
    func body(content: Content) -> some View {
        let offset = pull.distance
        let radius = min(38, offset * 0.45)
        content.clipShape(UnevenRoundedRectangle(topLeadingRadius: radius,
            bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: radius, style: .continuous))
            .offset(y: offset)
    }
}

/// Synced lyrics and artwork share one player and one selected music source.
struct FullScreenLyricsView: View {
    @Environment(AppCoordinator.self) private var coordinator
    // The presenting dashboard supplies its resolved appearance. Keep it separate
    // from the temporary dark presentation used by the album-colored lyrics.
    let appScheme: ColorScheme
    var usesSystemZoom = false

    private var coverLayout: CoverLayout { coordinator.artworkPalette.coverLayout }
    private var resolvedCoverStyle: CoverStyle { .classic }

    private func paperColor(_ rgb: CoverLayout.RGB, strength: Double = 1) -> Color {
        Color(red: Double(rgb.red) * strength / 255,
              green: Double(rgb.green) * strength / 255,
              blue: Double(rgb.blue) * strength / 255)
    }

    private var playerBase: Color {
        if resolvedCoverStyle == .immersive, let edge = coverLayout.edge {
            return paperColor(edge, strength: 0.54)
        }
        return coordinator.artworkPalette.base
    }

    private var lyricsBase: Color { coordinator.artworkPalette.base }

    @Environment(\.dismiss) private var dismiss

    @State private var baseFontSize: CGFloat = 31
    @State private var showControls: Bool = true
    @State private var pull = PlayerPull()
    @GestureState private var browsingDrag = false
    @Environment(\.scenePhase) private var playerPhase
    private var modeAnimation: Animation {
        reduceMotion ? .easeOut(duration: 0.15) : .smooth(duration: 0.39, extraBounce: 0)
    }
    @State private var controlsAutoHideTask: Task<Void, Never>?
    @State private var isUserScrollingLyrics: Bool = false
    @State private var scrollIdleTask: Task<Void, Never>?
    @State private var showQueueSheet: Bool = false
    @State private var prefersLyrics = true
    private var hasLyrics: Bool {
        !coordinator.isMarkedInstrumental && coordinator.lyrics?.hasDisplayableLyrics == true
    }
    private var showLyricsMode: Bool { prefersLyrics && hasLyrics }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var importTarget: PlaybackSnapshot?
    @State private var importMessage: String?
    @State private var confirmingRemoval = false

    var body: some View {
        GeometryReader { safeGeo in
            let isLandscape = safeGeo.size.width > safeGeo.size.height
            let displaysLyrics = isLandscape ? hasLyrics : showLyricsMode
            // Both lyrics and cover player stay fixed dark so light/dark system appearance never washes out the player.
            let scheme: ColorScheme = .dark

            let dockBottomPad: CGFloat = safeGeo.size.height >= 700 ? 18 : 12
            let dockSpacing: CGFloat = safeGeo.size.height < 680 ? 14 : 18
            let dockReservedHeight: CGFloat = safeGeo.size.height < 680 ? 228 : 252
            let fullWidth = safeGeo.size.width + safeGeo.safeAreaInsets.leading + safeGeo.safeAreaInsets.trailing
            let fullHeight = safeGeo.size.height + safeGeo.safeAreaInsets.top + safeGeo.safeAreaInsets.bottom

            ZStack(alignment: .topLeading) {
                albumColorBackdrop(size: CGSize(width: fullWidth, height: fullHeight), displaysLyrics: displaysLyrics)
                    .frame(width: fullWidth, height: fullHeight)
                    .clipped()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)

                ZStack(alignment: .bottom) {
                if isLandscape {
                    ZStack(alignment: .top) {
                        landscapeBody(size: safeGeo.size)
                        topHeaderBar(isLandscape: true)
                    }
                } else {
                    // Upper stage switches smoothly while the bottom dock stays 100% stationary (matches Apple Music Video 2)
                    ZStack(alignment: .top) {
                        if hasLyrics {
                            VStack(spacing: 0) {
                                topHeaderBar(isLandscape: false)
                                lyricsScrollCanvas(visible: showLyricsMode)
                                    .mask(
                                        LinearGradient(
                                            stops: showControls
                                                ? [
                                                    .init(color: .black, location: 0.0),
                                                    .init(color: .black, location: 0.44),
                                                    .init(color: .clear, location: 0.62)
                                                ]
                                                : [
                                                    .init(color: .black, location: 0.0),
                                                    .init(color: .black, location: 0.68),
                                                    .init(color: .clear, location: isUserScrollingLyrics ? 0.98 : 0.84),
                                                    .init(color: .clear, location: 1.0)
                                                ],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                    )
                                    .animation(.easeInOut(duration: 0.25), value: showControls)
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
                                                if value.translation.height > 28 && abs(value.translation.height) > abs(value.translation.width) {
                                                    revealControlsAndScheduleHide()
                                                }
                                            }
                                    )
                            }
                            .environment(\.playerLayerHidden, !showLyricsMode || playerPhase != .active)
                            .opacity(showLyricsMode ? 1 : 0)
                            .offset(y: showLyricsMode || reduceMotion ? 0 : 10)
                            .allowsHitTesting(showLyricsMode)
                            .accessibilityHidden(!showLyricsMode)
                            .transition(.opacity)
                        }
                        if !showLyricsMode {
                            artworkNowPlayingHeaderOnly(size: safeGeo.size, bottomClearance: dockReservedHeight)
                                .transition(.opacity)
                        }
                    }
                    .frame(width: safeGeo.size.width, height: safeGeo.size.height, alignment: .top)

                    // Single persistent hero album artwork — ONE view instance, zero doubling/ghosting on Cover <-> Lyrics morph
                    portraitHeroArtwork(safeSize: safeGeo.size, dockReservedHeight: dockReservedHeight)

                    // Single pinned bottom player dock — NEVER shifts vertically on Cover <-> Lyrics switch
                    if !showLyricsMode || showControls {
                        pinnedPortraitDock(spacing: dockSpacing, isLyricsMode: showLyricsMode)
                            .padding(.horizontal, 26)
                            .padding(.top, 8)
                            .padding(.bottom, dockBottomPad)
                            .background {
                                if showLyricsMode {
                                    LinearGradient(
                                        stops: [
                                            .init(color: .clear, location: 0.0),
                                            .init(color: lyricsBase.opacity(0.42), location: 0.28),
                                            .init(color: lyricsBase.opacity(0.82), location: 1.0)
                                        ],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                    .ignoresSafeArea(edges: .bottom)
                                }
                            }
                            .contentShape(Rectangle())
                            .onTapGesture {
                                if showLyricsMode {
                                    resetControlsAutoHideTimer()
                                }
                            }
                            .overlay(alignment: .top) {
                                if showLyricsMode {
                                    lyricsQuickActionsRow
                                        .padding(.horizontal, 26)
                                        .offset(y: -50)
                                        .transition(.opacity.combined(with: .scale(scale: 0.90, anchor: .bottom)))
                                }
                            }
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                    }
                }
                .frame(width: safeGeo.size.width, height: safeGeo.size.height)
                .padding(.top, safeGeo.safeAreaInsets.top)
                .padding(.bottom, safeGeo.safeAreaInsets.bottom)
                .padding(.leading, safeGeo.safeAreaInsets.leading)
                .padding(.trailing, safeGeo.safeAreaInsets.trailing)
            }
            .frame(width: fullWidth, height: fullHeight)
            .modifier(PlayerPullTransform(pull: pull))
            .offset(x: -safeGeo.safeAreaInsets.leading, y: -safeGeo.safeAreaInsets.top)
            .environment(\.colorScheme, scheme)
            .preferredColorScheme(scheme)
        }
        .onAppear {
            coordinator.forceSyncNow()
            coordinator.refreshAppleMusicPlaybackModes()
            resetControlsAutoHideTimer()
        }
        .onChange(of: hasLyrics) { _, available in
            controlsAutoHideTask?.cancel()
            showControls = true
            if available { resetControlsAutoHideTimer() }
        }
        .onDisappear {
            controlsAutoHideTask?.cancel()
            controlsAutoHideTask = nil
            scrollIdleTask?.cancel()
            scrollIdleTask = nil
        }
        .alert("Spotify 播放控制", isPresented: Binding(
            get: { coordinator.seekError != nil }, set: { if !$0 { coordinator.seekError = nil } }
        )) {
            Button("好", role: .cancel) {}
        } message: {
            Text(coordinator.seekError ?? "")
        }
        .alert("本機歌詞", isPresented: Binding(
            get: { importMessage != nil }, set: { if !$0 { importMessage = nil } }
        )) {
            Button("好", role: .cancel) {}
        } message: {
            Text(importMessage ?? "")
        }
        .confirmationDialog("移除〈\(importTarget?.title ?? "")〉的本機歌詞？",
                            isPresented: $confirmingRemoval, titleVisibility: .visible) {
            Button("移除並恢復自動配對", role: .destructive) {
                guard let target = importTarget else { return }
                do { try coordinator.removeImportedLyrics(for: target) }
                catch { importMessage = error.localizedDescription }
            }
        } message: {
            Text("只移除 App 裡的副本，原始檔案會保留。")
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
            .preferredColorScheme(appScheme)
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }

    }

    // Previous installations may have saved a local copy. Offer removal only.
    @ViewBuilder private var savedCopyMenu: some View {
        if coordinator.usingImportedLyrics {
            Button("移除本機歌詞", systemImage: "trash", role: .destructive) {
                importTarget = coordinator.snapshot
                confirmingRemoval = true
            }
            Divider()
        }
    }

    @ViewBuilder private var searchLyricsButton: some View {
        if coordinator.prefersCoverForTrack {
            Button("恢復這首歌的歌詞配對", systemImage: "arrow.counterclockwise") {
                coordinator.setCoverOnly(false)
            }
        } else {
            if hasLyrics {
                Button("歌詞錯誤，改看專輯", systemImage: "exclamationmark.bubble") {
                    coordinator.setCoverOnly(true)
                }
            }
            retryLyricsButton
        }
    }

    private var retryLyricsButton: some View {
        Button("重新搜尋歌詞", systemImage: "arrow.clockwise") {
            guard let snap = coordinator.snapshot else { return }
            Task {
                await coordinator.manualSearch(title: snap.title, artist: snap.artist)
                guard coordinator.snapshot?.importKey == snap.importKey,
                      !coordinator.usingImportedLyrics,
                      let first = coordinator.candidateLyrics.first else { return }
                coordinator.selectCandidateLyric(first)
            }
        }
        .disabled(coordinator.usingImportedLyrics)
    }

    private func switchPlayerMode() {
        guard hasLyrics else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        controlsAutoHideTask?.cancel()
        scrollIdleTask?.cancel()
        withAnimation(modeAnimation) {
            prefersLyrics.toggle()
            showControls = true
        }
        if showLyricsMode { resetControlsAutoHideTimer() }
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
        guard hasLyrics, !voiceOver else { return }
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
                        .fill(Color.white.opacity(isLandscape ? 0.36 : 0.36))
                        .frame(width: isLandscape ? 58 : 48, height: isLandscape ? 4.5 : 5)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(pullToDismissGesture(isLandscape: isLandscape), including: usesSystemZoom && !isLandscape ? .subviews : .all)
                .onTapGesture { dismissLyrics(wasLandscape: isLandscape) }
                .accessibilityLabel("回到首頁")
                .accessibilityAddTraits(.isButton)

            }
            .frame(height: isLandscape ? 24 : 22)
            .padding(.top, isLandscape ? 10 : 3)

            // Always-visible Apple Music-style frameless album header (Portrait only; never auto-hides)
            if !isLandscape {
                HStack(spacing: 14) {
                    Color.clear
                        .frame(width: 70, height: 70)
                        .accessibilityHidden(true)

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

                    // Local spectrum or streaming timing visualization
                    HStack(spacing: 4) {
                        AlbumPlaybackBars(
                            snapshot: coordinator.snapshot,
                            lyrics: coordinator.lyrics,
                            activeLineIndex: coordinator.activeLineIndex,
                            offsetMs: coordinator.trackOffsetMs + coordinator.effectiveGlobalAndRouteOffsetMs
                        )
                        .frame(width: 30, height: 40)

                        // More / Lyric Source Switcher, Font Size & Close Menu
                        Menu {
                            savedCopyMenu
                            Button("切換橫向模式", systemImage: "rectangle.landscape.rotate") {
                                toggleOrientation(currentlyLandscape: false)
                            }
                            searchLyricsButton
                            Divider()
                            Button("歌詞提前 0.5 秒", systemImage: "backward.frame") {
                                coordinator.updateTrackOffset(coordinator.trackOffsetMs + 500)
                            }
                            Button("歌詞延後 0.5 秒", systemImage: "forward.frame") {
                                coordinator.updateTrackOffset(coordinator.trackOffsetMs - 500)
                            }
                            if coordinator.trackOffsetMs != 0 {
                                let dir = coordinator.trackOffsetMs > 0 ? "提前" : "延後"
                                Button("重置歌詞時間（目前\(dir) \(Int(abs(coordinator.trackOffsetMs)))ms）", systemImage: "arrow.uturn.backward") {
                                    coordinator.updateTrackOffset(0)
                                }
                            }
                            Divider()
                            if coordinator.canTranslate {
                                Button(coordinator.showTranslation ? "隱藏繁中翻譯" : "顯示繁中翻譯", systemImage: "captions.bubble") {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        coordinator.showTranslation.toggle()
                                    }
                                }
                                Divider()
                            }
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
                .padding(.leading, 30)
                .padding(.trailing, 14)
                .padding(.top, 4)
                .padding(.bottom, 8)
                .contentShape(Rectangle())
                .simultaneousGesture(pullToDismissGesture(isLandscape: false), including: usesSystemZoom ? .subviews : .all)
            }
        }
    }

    /// Only the grabber, header and cover stage participate. Sliders and lyric scrolling stay independent.
    private func pullToDismissGesture(isLandscape: Bool) -> some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .global)
            .onChanged { value in
                let dy = value.translation.height
                guard dy > 0, dy > abs(value.translation.width) else {
                    pull.distance = 0
                    return
                }
                pull.distance = dy <= 220 ? dy : 220 + (dy - 220) * 0.35
            }
            .onEnded { value in
                let dy = value.translation.height
                let predicted = value.predictedEndTranslation.height
                if dy > abs(value.translation.width), dy >= 18, (dy >= 80 || predicted >= 170) {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    dismissLyrics(wasLandscape: isLandscape)
                } else {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                        pull.distance = 0
                    }
                }
            }
    }

    // MARK: - Portrait cover stage spacer (actual artwork lives as ONE persistent hero view in ZStack)
    private var coverStage: some View {
        Color.clear
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.top, 8)
            .padding(.bottom, 14)
            // The animated cover floats above this surface and passes touches through.
            .contentShape(Rectangle())
            .gesture(pullToDismissGesture(isLandscape: false), including: usesSystemZoom ? .subviews : .all)
            .accessibilityHidden(true)
    }

    /// Single persistent album artwork view shared by both Portrait Cover & Lyrics modes.
    private func portraitHeroArtwork(safeSize: CGSize, dockReservedHeight: CGFloat) -> some View {
        let isPlaying = coordinator.snapshot?.isPlaying == true
        let headerRowY: CGFloat = 25 + 4 + 4 + 35 // grabber(25) + VStack spacing(4) + top pad(4) + half thumb(35)
        let headerThumbX: CGFloat = 30 + 35       // leading pad(30) + half thumb(35)
        let headerThumbSize: CGFloat = 70

        let coverTopY: CGFloat = 21 + 8           // grabber(21) + coverStage top pad(8)
        let coverFooterHeight: CGFloat = 64       // title/artist/ellipsis(52) + bottom pad(12)
        let stageH = max(180, safeSize.height - dockReservedHeight - coverFooterHeight - coverTopY - 14)
        let coverArtSize = coverLayout.fittedSize(
            in: CGSize(width: safeSize.width, height: max(1, stageH - 16)),
            style: resolvedCoverStyle
        )
        let seamless = !showLyricsMode && resolvedCoverStyle == .immersive
        let coverCenterX = safeSize.width / 2
        let coverCenterY = coverTopY + stageH / 2

        // Square artwork keeps the same layout size. Only its transform travels.
        // Portrait artwork retains the original fit-to-square crop behavior.
        let geometry = CoverTransition(size: coverArtSize, thumbnail: headerThumbSize, showingLyrics: showLyricsMode)
        let targetSize = geometry.canvas
        let thumbScale = geometry.scale
        let targetX = showLyricsMode ? headerThumbX : coverCenterX
        let targetY = showLyricsMode ? headerRowY : coverCenterY
        let targetScale: CGFloat = (!showLyricsMode && !reduceMotion && !isPlaying) ? 0.84 : 1.0
        let targetShadowOpacity: Double = showLyricsMode ? 0.30 : (isPlaying ? 0.44 : 0.24)
        let targetShadowRadius: CGFloat = showLyricsMode ? 10 : (isPlaying ? 26 : 10)
        let targetShadowY: CGFloat = showLyricsMode ? 4 : (isPlaying ? 14 : 4)

        return Button {
            if showLyricsMode {
                switchPlayerMode()
            }
        } label: {
            Group {
                if let image = coordinator.artworkImage {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: geometry.crop ? .fill : .fit)
                } else {
                    placeholderArtwork
                }
            }
            .frame(width: targetSize.width, height: targetSize.height)
            .clipShape(RoundedRectangle(cornerRadius: seamless ? 0 : 12 / thumbScale, style: .continuous))
            .mask {
                // Feather only the outer paper margin; preserve titles and subject.
                if seamless && coverLayout.edge != nil {
                    LinearGradient(stops: edgeStops, startPoint: .top, endPoint: .bottom)
                        .mask(LinearGradient(stops: edgeStops, startPoint: .leading, endPoint: .trailing))
                } else {
                    Color.white
                }
            }
            .shadow(color: .black.opacity(seamless ? 0 : targetShadowOpacity), radius: targetShadowRadius, x: 0, y: targetShadowY)
            .scaleEffect(targetScale * thumbScale)
            .frame(width: showLyricsMode ? headerThumbSize : coverArtSize.width,
                   height: showLyricsMode ? headerThumbSize : coverArtSize.height)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(showLyricsMode)
        .accessibilityLabel(showLyricsMode ? "顯示專輯封面" : "專輯封面")
        .position(x: targetX, y: targetY)
        .animation(
            modeAnimation,
            value: showLyricsMode
        )
        .animation(
            reduceMotion ? nil : .spring(response: 0.50, dampingFraction: 0.68),
            value: isPlaying
        )
    }

    private var edgeStops: [Gradient.Stop] {
        [.init(color: .clear, location: 0), .init(color: .black, location: 0.024),
         .init(color: .black, location: 0.976), .init(color: .clear, location: 1)]
    }

    private func artworkNowPlayingHeaderOnly(size: CGSize, bottomClearance: CGFloat) -> some View {
        VStack(spacing: 0) {
            // Swipe-down grabber bar
            Capsule()
                .fill(Color.white.opacity(0.38))
                .frame(width: 44, height: 5)
                .padding(.top, 8)
                .padding(.bottom, 8)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
                .gesture(pullToDismissGesture(isLandscape: false), including: usesSystemZoom ? .subviews : .all)
                .onTapGesture { dismissLyrics(wasLandscape: false) }
                .accessibilityLabel("回到首頁")
                .accessibilityAddTraits(.isButton)

            coverStage

            // Track title & artist + `...` menu anchored cleanly above the stationary bottom dock
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    AppleMusicMarqueeText(
                        text: coordinator.snapshot?.title ?? "等待播放音樂",
                        font: .system(size: 21, weight: .bold),
                        color: Color.white
                    )
                    .frame(height: 26)

                    AppleMusicMarqueeText(
                        text: coordinator.snapshot?.artist ?? coordinator.selectedSource.rawValue,
                        font: .system(size: 18, weight: .regular),
                        color: Color.white.opacity(0.68)
                    )
                    .frame(height: 23)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Menu {
                    savedCopyMenu
                    searchLyricsButton
                    if coordinator.canTranslate {
                        Button(coordinator.showTranslation ? "隱藏繁中翻譯" : "顯示繁中翻譯", systemImage: "captions.bubble") {
                            coordinator.showTranslation.toggle()
                        }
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
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.92))
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.white.opacity(0.16)))
                        .contentShape(Circle())
                }
            }
            .padding(.horizontal, 26)
            .padding(.bottom, 12)
        }
        .padding(.bottom, bottomClearance)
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

    // MARK: - Apple Music Style Landscape Split-Screen
    private func landscapeBody(size: CGSize) -> some View {
        @Bindable var coord = coordinator
        let artSize = min(max(size.height - 68, 210), size.width * 0.42)
        let coverTopInset = max(28, (size.height - artSize) / 2)

        return HStack(alignment: .top, spacing: 36) {
            // Left Column: Vertically centered Apple Music square album cover
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                openMusicApp()
            } label: {
                albumThumbnail
                    .frame(width: artSize, height: artSize)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .shadow(color: .black.opacity(0.38), radius: 20, y: 10)
            }
            .buttonStyle(.plain)
            .padding(.top, coverTopInset)

            // Right Column: Header aligned just below cover top | Lyrics | Tap-to-reveal Controls
            VStack(spacing: 0) {
                // Always-visible Apple Music landscape header aligned to album cover top
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        AppleMusicMarqueeText(
                            text: coordinator.snapshot?.title ?? "等待播放音樂",
                            font: .system(size: 19, weight: .bold),
                            color: Color.white
                        )
                        AppleMusicMarqueeText(
                            text: coordinator.snapshot?.artist ?? coordinator.selectedSource.rawValue,
                            font: .system(size: 17, weight: .regular),
                            color: Color.white.opacity(0.62)
                        )
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    HStack(spacing: 4) {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            toggleOrientation(currentlyLandscape: true)
                        } label: {
                            Image(systemName: "rectangle.portrait.rotate")
                                .font(.system(size: 19, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.92))
                                .frame(width: 40, height: 40)
                                .contentShape(Circle())
                        }
                        .buttonStyle(AppleMusicCircleButtonStyle())
                        .accessibilityLabel("切回直向模式")

                        Menu {
                            savedCopyMenu
                            Button("切回直向模式", systemImage: "rectangle.portrait.rotate") {
                                toggleOrientation(currentlyLandscape: true)
                            }
                            searchLyricsButton
                            Divider()
                            Button("歌詞提前 0.5 秒", systemImage: "backward.frame") {
                                coordinator.updateTrackOffset(coordinator.trackOffsetMs + 500)
                            }
                            Button("歌詞延後 0.5 秒", systemImage: "forward.frame") {
                                coordinator.updateTrackOffset(coordinator.trackOffsetMs - 500)
                            }
                            if coordinator.trackOffsetMs != 0 {
                                let dir = coordinator.trackOffsetMs > 0 ? "提前" : "延後"
                                Button("重置歌詞時間（目前\(dir) \(Int(abs(coordinator.trackOffsetMs)))ms）", systemImage: "arrow.uturn.backward") {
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
                                .font(.system(size: 19, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(0.92))
                                .frame(width: 40, height: 40)
                                .contentShape(Circle())
                        }
                    }
                }
                .padding(.top, coverTopInset + 10)
                .padding(.bottom, 10)

                // Lyrics canvas with smooth top/bottom fade & tap-to-reveal floating control bar
                ZStack(alignment: .bottom) {
                    lyricsScrollCanvas(visible: true)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .mask {
                            LinearGradient(
                                stops: showControls
                                    ? [
                                        .init(color: .clear, location: 0.0),
                                        .init(color: .black, location: 0.06),
                                        .init(color: .black, location: 0.52),
                                        .init(color: .clear, location: 0.76),
                                        .init(color: .clear, location: 1.0)
                                    ]
                                    : [
                                        .init(color: .clear, location: 0.0),
                                        .init(color: .black, location: 0.06),
                                        .init(color: .black, location: 0.72),
                                        .init(color: .clear, location: isUserScrollingLyrics ? 0.98 : 0.90),
                                        .init(color: .clear, location: 1.0)
                                    ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        }
                        .animation(.easeInOut(duration: 0.25), value: showControls)
                        .clipped()
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if showControls {
                                hideControlsNow()
                            } else {
                                revealControlsAndScheduleHide()
                            }
                        }

                    if !hasLyrics || showControls {
                        VStack(spacing: 12) {
                            if let snap = coordinator.snapshot, snap.duration > 0 {
                                PlaybackProgressBar(
                                    snapshot: snap,
                                    audioFormat: coordinator.audioFormat,
                                    onSeek: { targetTime in
                                        coordinator.seek(to: targetTime)
                                        resetControlsAutoHideTimer()
                                    }
                                )
                            }

                            HStack(spacing: 16) {
                                if coordinator.canTranslate {
                                    Button {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                                            coord.showTranslation.toggle()
                                        }
                                        resetControlsAutoHideTimer()
                                    } label: {
                                        Group {
                                            if #available(iOS 17.4, *) {
                                                Image(systemName: "translate")
                                                    .font(.system(size: 16, weight: .semibold))
                                            } else {
                                                Image(systemName: coord.showTranslation ? "captions.bubble.fill" : "captions.bubble")
                                                    .font(.system(size: 16, weight: .semibold))
                                            }
                                        }
                                        .foregroundStyle(coord.showTranslation ? Color.black.opacity(0.88) : Color.white.opacity(0.92))
                                        .frame(width: 40, height: 40)
                                        .background(
                                            Circle()
                                                .fill(coord.showTranslation ? Color.white.opacity(0.92) : Color.white.opacity(0.16))
                                        )
                                        .contentShape(Circle())
                                    }
                                    .buttonStyle(AppleMusicCircleButtonStyle())
                                }

                                Spacer(minLength: 4)

                                HStack(spacing: 28) {
                                    Button {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        coordinator.previousTrack()
                                        resetControlsAutoHideTimer()
                                    } label: {
                                        Image(systemName: "backward.fill")
                                            .font(.system(size: 22, weight: .semibold))
                                            .frame(width: 44, height: 44)
                                    }
                                    .buttonStyle(AppleMusicTransportButtonStyle())

                                    Button {
                                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                        coordinator.togglePlayPause()
                                        resetControlsAutoHideTimer()
                                    } label: {
                                        Image(systemName: coordinator.snapshot?.isPlaying == true ? "pause.fill" : "play.fill")
                                            .font(.system(size: 28, weight: .bold))
                                            .contentTransition(.symbolEffect(.replace))
                                            .frame(width: 48, height: 48)
                                    }
                                    .buttonStyle(AppleMusicTransportButtonStyle())

                                    Button {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        coordinator.nextTrack()
                                        resetControlsAutoHideTimer()
                                    } label: {
                                        Image(systemName: "forward.fill")
                                            .font(.system(size: 22, weight: .semibold))
                                            .frame(width: 44, height: 44)
                                    }
                                    .buttonStyle(AppleMusicTransportButtonStyle())
                                }
                                .foregroundStyle(Color.white)

                                Spacer(minLength: 4)

                                Button {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    showQueueSheet = true
                                    resetControlsAutoHideTimer()
                                } label: {
                                    ZStack(alignment: .topTrailing) {
                                        Image(systemName: "list.bullet")
                                            .font(.system(size: 18, weight: .semibold))
                                            .foregroundStyle(Color.white.opacity(0.90))
                                            .frame(width: 40, height: 40)

                                        if let badgeIcon = queueBadgeSymbol {
                                            Image(systemName: badgeIcon)
                                                .font(.system(size: 8.5, weight: .bold))
                                                .foregroundStyle(Color.white)
                                                .frame(width: 16, height: 16)
                                                .background(Circle().fill(Color.white.opacity(0.26)))
                                                .offset(x: 3, y: -1)
                                        }
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(AppleMusicCircleButtonStyle())
                            }
                        }
                        .padding(.top, 10)
                        .padding(.bottom, 10)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            resetControlsAutoHideTimer()
                        }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.leading, 20)
        .padding(.trailing, 24)
        .frame(width: size.width, height: size.height, alignment: .top)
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
        controlsAutoHideTask?.cancel()
        scrollIdleTask?.cancel()
        dismiss()
    }

    @ViewBuilder
    private func albumColorBackdrop(size: CGSize, displaysLyrics: Bool) -> some View {
        let moving = playerPhase == .active && !reduceMotion && coordinator.snapshot?.isPlaying == true
        ZStack {
            AlbumLyricBackground(
                artwork: coordinator.blurredArtworkImage,
                palette: coordinator.artworkPalette,
                size: size,
                moving: moving
            )
            if !displaysLyrics && resolvedCoverStyle == .immersive {
                if let edge = coverLayout.edge {
                    paperColor(edge)
                }
                LinearGradient(stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .clear, location: 0.40),
                    .init(color: playerBase, location: 0.61),
                    .init(color: .black.opacity(0.75), location: 1)
                ], startPoint: .top, endPoint: .bottom)
                LinearGradient(colors: [.clear, .black.opacity(0.42), .black.opacity(0.60)],
                               startPoint: UnitPoint(x: 0.5, y: 0.37), endPoint: .bottom)
            }
        }
    }

    // MARK: - Immersive Scrolling Lyrics Canvas
    private func lyricsScrollCanvas(visible: Bool) -> some View {
        Group {
            if hasLyrics, let doc = coordinator.lyrics {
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

                            ForEach(doc.lines.indices, id: \.self) { idx in
                                let line = doc.lines[idx]
                                VStack(alignment: .leading, spacing: 26) {
                                    BeautifulLyricRow(
                                        line: line,
                                        index: idx,
                                        activeIndex: coordinator.activeLineIndex,
                                        snapshot: coordinator.snapshot,
                                        offsetMs: totalOffsetMs,
                                        baseFontSize: baseFontSize,
                                        showTranslation: coordinator.showTranslation && !coordinator.isChineseSong,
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
                                .id(idx)
                            }

                            // Apple Music-style Song Credits & Up Next Footer
                            lyricsFooterSection
                        }
                        .padding(.horizontal, 30)
                        .padding(.top, 36)
                        .padding(.bottom, 160)
                    }
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: .black, location: 0.08),
                                .init(color: .black, location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .onChange(of: LyricAnchor(document: doc.id, index: coordinator.activeLineIndex), initial: true) { old, new in
                        let initial = old.document != new.document || old == new
                        if initial {
                            scrollIdleTask?.cancel()
                            isUserScrollingLyrics = false
                        }
                        guard !isUserScrollingLyrics else { return }
                        alignLyrics(proxy, document: doc, animated: visible && !initial)
                    }
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 8)
                            .updating($browsingDrag) { value, state, _ in
                                if abs(value.translation.height) > abs(value.translation.width) { state = true }
                            }
                    )
                    .onChange(of: browsingDrag) { _, dragging in
                        scrollIdleTask?.cancel()
                        guard visible else { return }
                        if dragging {
                            withAnimation(.easeOut(duration: 0.2)) { isUserScrollingLyrics = true }
                        } else if isUserScrollingLyrics {
                            scrollIdleTask = Task { @MainActor in
                                do { try await Task.sleep(for: .milliseconds(2800)) } catch { return }
                                guard !Task.isCancelled else { return }
                                isUserScrollingLyrics = false
                                alignLyrics(proxy, document: doc, animated: true)
                            }
                        }
                    }
                    .onChange(of: visible) { _, shown in
                        if !shown && isUserScrollingLyrics {
                            scrollIdleTask?.cancel()
                            isUserScrollingLyrics = false
                            alignLyrics(proxy, document: doc, animated: false)
                        }
                    }
                    .onDisappear { scrollIdleTask?.cancel() }
                }
            } else {
                Color.clear.allowsHitTesting(false)
            }
        }
    }

    private struct LyricAnchor: Equatable {
        let document: String
        let index: Int?
    }

    private func alignLyrics(_ proxy: ScrollViewProxy, document: LyricsDocument, animated: Bool) {
        guard !document.lines.isEmpty else { return }
        let current = coordinator.activeLineIndex.flatMap { document.lines.indices.contains($0) ? $0 : nil }
        let target = current ?? ((document.lines[0].startTime >= 5 && coordinator.snapshot != nil) ? -1 : 0)
        let animate = animated && !reduceMotion
        var transaction = Transaction(animation: animate ? .smooth(duration: 0.46) : nil)
        transaction.disablesAnimations = !animate
        withTransaction(transaction) {
            proxy.scrollTo(target, anchor: current == nil ? .top : UnitPoint(x: 0.5, y: 0.14))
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

    // MARK: - Floating Translate & Rotate Pills (Overlay above stationary dock in Lyrics mode)
    private var lyricsQuickActionsRow: some View {
        LFGlassContainer(spacing: 12) {
            HStack {
                if coordinator.canTranslate {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                            coordinator.showTranslation.toggle()
                        }
                        resetControlsAutoHideTimer()
                    } label: {
                        Group {
                            if #available(iOS 17.4, *) {
                                Image(systemName: "translate")
                                    .font(.system(size: 18, weight: .semibold))
                            } else {
                                Image(systemName: coordinator.showTranslation ? "captions.bubble.fill" : "captions.bubble")
                                    .font(.system(size: 18, weight: .semibold))
                            }
                        }
                        .foregroundStyle(coordinator.showTranslation ? Color.black.opacity(0.88) : Color.white.opacity(0.94))
                        .frame(width: 42, height: 42)
                        .background {
                            if coordinator.showTranslation {
                                Circle().fill(Color.white.opacity(0.92))
                            }
                        }
                        .contentShape(Circle())
                        .lfLiquidGlass(in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(coordinator.showTranslation ? "隱藏繁中翻譯" : "顯示繁中翻譯")
                }

                Spacer()

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    toggleOrientation(currentlyLandscape: false)
                    resetControlsAutoHideTimer()
                } label: {
                    Image(systemName: "rectangle.landscape.rotate")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.94))
                        .frame(width: 42, height: 42)
                        .contentShape(Circle())
                        .lfLiquidGlass(in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("切換橫向模式")
            }
        }
    }

    // MARK: - Single Stationary Bottom Player Dock (Zero Vertical Jump on Cover <-> Lyrics Switch)
    private func pinnedPortraitDock(spacing: CGFloat, isLyricsMode: Bool) -> some View {
        VStack(spacing: spacing) {
            // Row 1: Expandable Playback Progress Bar + Centered Audio Format Badge
            if let snap = coordinator.snapshot, snap.duration > 0 {
                PlaybackProgressBar(
                    snapshot: snap,
                    audioFormat: coordinator.audioFormat,
                    onSeek: { targetTime in
                        coordinator.seek(to: targetTime)
                        if isLyricsMode { resetControlsAutoHideTimer() }
                    }
                )
            }

            // Row 2: Large Native Apple Music Transport Controls
            HStack(spacing: 36) {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    coordinator.previousTrack()
                    if isLyricsMode { resetControlsAutoHideTimer() }
                } label: {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 28, weight: .semibold))
                        .frame(width: 68, height: 64)
                        .contentShape(Rectangle())
                }
                .buttonStyle(AppleMusicTransportButtonStyle())
                .accessibilityLabel("上一首")

                Button {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    coordinator.togglePlayPause()
                    if isLyricsMode { resetControlsAutoHideTimer() }
                } label: {
                    Image(systemName: coordinator.snapshot?.isPlaying == true ? "pause.fill" : "play.fill")
                        .font(.system(size: 38, weight: .bold))
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 72, height: 68)
                        .contentShape(Rectangle())
                }
                .buttonStyle(AppleMusicTransportButtonStyle())
                .accessibilityLabel(coordinator.snapshot?.isPlaying == true ? "暫停" : "播放")

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    coordinator.nextTrack()
                    if isLyricsMode { resetControlsAutoHideTimer() }
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 28, weight: .semibold))
                        .frame(width: 68, height: 64)
                        .contentShape(Rectangle())
                }
                .buttonStyle(AppleMusicTransportButtonStyle())
                .accessibilityLabel("下一首")
            }
            .foregroundStyle(Color.white)
            .padding(.vertical, 2)

            // Row 3: Real Interactive System Volume Slider
            AppleMusicVolumeSlider(
                onInteraction: {
                    if isLyricsMode { resetControlsAutoHideTimer() }
                }
            )

            // Row 4: Bottom 3-Column Utility Row (Lyrics Toggle | AirPlay Route Picker | Queue + Mode Badge)
            HStack(spacing: 0) {
                Button(action: switchPlayerMode) {
                    Image(systemName: isLyricsMode ? "quote.bubble.fill" : "quote.bubble")
                        .font(.system(size: isLyricsMode ? 17 : 19, weight: .semibold))
                        .foregroundStyle(isLyricsMode ? Color.black.opacity(0.86) : Color.white.opacity(0.86))
                        .frame(width: 38, height: 38)
                        .background(
                            Circle()
                                .fill(isLyricsMode ? Color.white.opacity(0.86) : Color.clear)
                        )
                        .contentShape(Circle())
                        .animation(.spring(response: 0.28, dampingFraction: 0.74), value: isLyricsMode)
                }
                .buttonStyle(AppleMusicCircleButtonStyle())
                .disabled(!hasLyrics)
                .opacity(hasLyrics ? 1 : 0.42)
                .accessibilityLabel(!hasLyrics ? "目前無歌詞" : (isLyricsMode ? "顯示專輯封面" : "顯示歌詞"))
                .frame(maxWidth: .infinity)

                AirPlayRoutePickerView()
                    .frame(width: 38, height: 38)
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel("音訊輸出裝置")

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    showQueueSheet = true
                    if isLyricsMode { resetControlsAutoHideTimer() }
                } label: {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: "list.bullet")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.86))
                            .frame(width: 40, height: 40)

                        if let badgeIcon = queueBadgeSymbol {
                            Image(systemName: badgeIcon)
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(Color.white)
                                .frame(width: 18, height: 18)
                                .background(Circle().fill(Color.white.opacity(0.26)))
                                .offset(x: 4, y: -2)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(AppleMusicCircleButtonStyle())
                .accessibilityLabel("待播清單")
                .frame(maxWidth: .infinity)
            }
            .padding(.top, 2)
        }
    }

    private var queueBadgeSymbol: String? {
        if coordinator.isShuffleEnabled {
            return "shuffle"
        }
        switch coordinator.repeatMode {
        case .one: return "repeat.1"
        case .all: return "repeat"
        case .off: return nil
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
    @Environment(\.playerLayerHidden) private var layerHidden
    @Environment(\.colorSchemeContrast) private var contrast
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

    @MainActor private static let displayCache: NSCache<NSString, NSString> = {
        let cache = NSCache<NSString, NSString>()
        cache.countLimit = 512
        cache.totalCostLimit = 256 * 1024
        return cache
    }()

    @MainActor private func displayText(_ value: String) -> String {
        guard convertToTraditional else { return value }
        if let cached = Self.displayCache.object(forKey: value as NSString) { return cached as String }
        let result = LyricTranslator.toTraditionalChinese(value)
        Self.displayCache.setObject(result as NSString, forKey: value as NSString,
                                    cost: (value.utf16.count + result.utf16.count) * 2)
        return result
    }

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
        if contrast == .increased {
            return isActive ? 1.0 : 0.58
        }
        if isBrowsing {
            return isActive ? 1.0 : 0.38
        }
        if isActive { return 1.0 }
        if signedDistance < 0 {
            return absDistance == 1 ? 0.22 : 0.13
        }
        switch absDistance {
        case 1: return 0.42
        case 2: return 0.33
        case 3: return 0.24
        default: return 0.16
        }
    }

    private var targetBlur: CGFloat {
        if isBrowsing || isActive || contrast == .increased { return 0 }
        if signedDistance < 0 {
            return absDistance == 1 ? 3.1 : 4.0
        }
        switch absDistance {
        case 1: return 1.8
        case 2: return 2.8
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
                TimelineView(.animation(minimumInterval: 1.0 / 60, paused: layerHidden || !snapshot.isPlaying)) { timeline in
                    let pos = snapshot.currentPosition(at: timeline.date, offsetMs: offsetMs)
                    AppleMusicSweepText(
                        line: line,
                        currentPosition: pos,
                        fontSize: fontSize,
                        textAlignment: textAlignment
                    )
                }
            } else {
                Text(displayText(line.text))
                    .font(.system(size: fontSize, weight: .heavy))
                    .tracking(-0.55)
                    .foregroundStyle(Color.primary.opacity(targetOpacity))
                    .multilineTextAlignment(textAlignment)
                    .lineSpacing(2.5)
                    .shadow(color: isActive ? LFDesign.inverseLabel.opacity(0.32) : .clear, radius: isActive ? 8 : 0, y: isActive ? 2 : 0)
            }

            if showTranslation, let trans = line.translatedText, !trans.isEmpty {
                Text(displayText(trans))
                    .font(.system(size: max(15, fontSize * 0.54), weight: .semibold))
                    .foregroundStyle(Color.primary.opacity(isActive ? (contrast == .increased ? 0.95 : 0.62) : targetOpacity * 0.85))
                    .multilineTextAlignment(textAlignment)
                    .lineSpacing(2.0)
                    .shadow(color: isActive ? LFDesign.inverseLabel.opacity(0.24) : .clear, radius: isActive ? 4 : 0, y: isActive ? 1 : 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: isBackgroundVocal ? .trailing : .leading)
        .scaleEffect(targetScale, anchor: isBackgroundVocal ? .trailing : .leading)
        .offset(y: targetOffsetY)
        .blur(radius: targetBlur)
        .animation(layerHidden ? nil : .spring(duration: 0.44, bounce: 0.05).delay(cascadeDelay), value: activeIndex)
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
        let text = line.text
        let total = Double(max(1, text.count))
        let feather = max(3.5, total * 0.14)
        let head = normalizedProgress * (total + feather)

        let attributed: AttributedString = {
            var attr = AttributedString(text)
            var charIndex = 0.0
            var cursor = attr.startIndex
            while cursor < attr.endIndex {
                let next = attr.index(afterCharacter: cursor)
                let alpha = min(1.0, max(0.0, (head - charIndex) / feather))
                let opacity = 0.36 + 0.64 * alpha
                attr[cursor..<next].foregroundColor = Color.white.opacity(opacity)
                cursor = next
                charIndex += 1.0
            }
            return attr
        }()

        Text(attributed)
            .font(.system(size: fontSize, weight: .bold))
            .tracking(-0.35)
            .multilineTextAlignment(textAlignment)
            .lineSpacing(3.5)
            .shadow(color: Color.white.opacity(0.24), radius: 10)
    }
}

// MARK: - Apple Music 3-Dot Instrumental Interlude (Staggered Fill, Breathing Wave & Vanish Exit)
private struct BeautifulInterludeSlot: View {
    @Environment(\.playerLayerHidden) private var layerHidden
    let snapshot: PlaybackSnapshot
    let offsetMs: Double
    let gapStart: TimeInterval
    let gapEnd: TimeInterval
    let isActiveSlot: Bool

    var body: some View {
        if isActiveSlot {
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: layerHidden || !snapshot.isPlaying)) { timeline in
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
    var audioFormat: AudioFormatInfo? = nil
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
            let barHeight: CGFloat = isDragging ? 10 : 6

            VStack(spacing: 6) {
                GeometryReader { geo in
                    let width = max(1, geo.size.width)
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.24))
                            .frame(height: barHeight)

                        Capsule()
                            .fill(Color.white.opacity(isDragging ? 1.0 : 0.88))
                            .frame(width: width * CGFloat(min(1, max(0, shownFraction))), height: barHeight)
                    }
                    .animation(.spring(response: 0.26, dampingFraction: 0.72), value: isDragging)
                    .frame(maxHeight: .infinity, alignment: .center)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                if !isDragging {
                                    isDragging = true
                                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                                }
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
                .frame(height: 24)

                ZStack {
                    HStack {
                        Text(Self.formatTime(shownElapsed))
                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                            .foregroundStyle(Color.white.opacity(isDragging ? 0.95 : 0.65))
                        Spacer()
                        Text("-\(Self.formatTime(shownRemaining))")
                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                            .foregroundStyle(Color.white.opacity(isDragging ? 0.95 : 0.65))
                    }

                    if let fmt = audioFormat {
                        HStack(spacing: 4) {
                            Image(systemName: fmt.iconName)
                                .font(.system(size: 10, weight: .bold))
                            Text(fmt.label)
                                .font(.system(size: 10.5, weight: .semibold))
                                .lineLimit(1)
                        }
                        .foregroundStyle(Color.white.opacity(0.86))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3.5)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color.white.opacity(0.14))
                        )
                        .transition(.opacity.combined(with: .scale(scale: 0.94)))
                    }
                }
                .animation(.easeInOut(duration: 0.2), value: audioFormat)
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

// MARK: - Apple Music Tactile Button Styles
private struct AppleMusicTransportButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                Circle()
                    .fill(Color.white.opacity(configuration.isPressed ? 0.22 : 0))
                    .scaleEffect(configuration.isPressed ? 1.05 : 0.80)
            )
            .scaleEffect(configuration.isPressed ? 0.82 : 1.0)
            .animation(.spring(response: 0.24, dampingFraction: 0.62), value: configuration.isPressed)
    }
}

private struct AppleMusicCircleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.86 : 1.0)
            .opacity(configuration.isPressed ? 0.82 : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.66), value: configuration.isPressed)
    }
}

// MARK: - Real System Volume Slider (Apple Music Expanding Pill)
private final class SystemVolumeController: NSObject, ObservableObject {
    @Published var volume: Float = AVAudioSession.sharedInstance().outputVolume
    private var observation: NSKeyValueObservation?
    weak var mountedVolumeView: MPVolumeView?

    override init() {
        super.init()
        let session = AVAudioSession.sharedInstance()
        try? session.setActive(true, options: .notifyOthersOnDeactivation)
        self.volume = session.outputVolume
        self.observation = session.observe(\.outputVolume, options: [.new]) { [weak self] _, change in
            guard let newValue = change.newValue else { return }
            DispatchQueue.main.async {
                self?.volume = newValue
            }
        }
    }

    deinit {
        observation?.invalidate()
    }

    func setSystemVolume(_ value: Float) {
        let clamped = min(1, max(0, value))
        self.volume = clamped
        DispatchQueue.main.async { [weak self] in
            guard let slider = self?.mountedVolumeView?.subviews.compactMap({ $0 as? UISlider }).first else { return }
            slider.setValue(clamped, animated: false)
            slider.sendActions(for: .valueChanged)
        }
    }
}

private struct HiddenSystemVolumeHost: UIViewRepresentable {
    let controller: SystemVolumeController

    func makeUIView(context: Context) -> MPVolumeView {
        let view = MPVolumeView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
        view.alpha = 0.01
        controller.mountedVolumeView = view
        return view
    }

    func updateUIView(_ uiView: MPVolumeView, context: Context) {
        controller.mountedVolumeView = uiView
    }
}

private struct AppleMusicVolumeSlider: View {
    var onInteraction: () -> Void = {}

    @StateObject private var controller = SystemVolumeController()
    @State private var isDragging = false
    @State private var dragVolume: Double = 0.5

    var body: some View {
        let shownVolume = isDragging ? dragVolume : Double(controller.volume)
        let barHeight: CGFloat = isDragging ? 11 : 6
        let atMin = isDragging && shownVolume <= 0.01
        let atMax = isDragging && shownVolume >= 0.99

        HStack(spacing: 12) {
            Image(systemName: "speaker.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.white.opacity(atMin ? 0.96 : 0.62))
                .scaleEffect(atMin ? 1.18 : 1.0)
                .animation(.spring(response: 0.22, dampingFraction: 0.62), value: atMin)

            GeometryReader { geo in
                let width = max(1, geo.size.width)
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.24))
                        .frame(height: barHeight)

                    Capsule()
                        .fill(Color.white.opacity(isDragging ? 1.0 : 0.88))
                        .frame(width: width * CGFloat(min(1, max(0, shownVolume))), height: barHeight)
                }
                .animation(.spring(response: 0.26, dampingFraction: 0.72), value: isDragging)
                .frame(maxHeight: .infinity, alignment: .center)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            if !isDragging {
                                isDragging = true
                                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                            }
                            let frac = min(1, max(0, Double(value.location.x / width)))
                            dragVolume = frac
                            controller.setSystemVolume(Float(frac))
                            onInteraction()
                        }
                        .onEnded { value in
                            let frac = min(1, max(0, Double(value.location.x / width)))
                            dragVolume = frac
                            controller.setSystemVolume(Float(frac))
                            isDragging = false
                            onInteraction()
                        }
                )
            }
            .frame(height: 24)

            Image(systemName: "speaker.wave.3.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.white.opacity(atMax ? 0.96 : 0.62))
                .scaleEffect(atMax ? 1.18 : 1.0)
                .animation(.spring(response: 0.22, dampingFraction: 0.62), value: atMax)
        }
        .background(
            HiddenSystemVolumeHost(controller: controller)
                .frame(width: 1, height: 1)
                .opacity(0.01)
                .allowsHitTesting(false)
        )
    }
}

// MARK: - Native AirPlay / Audio Route Picker
private struct AirPlayRoutePickerView: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.tintColor = UIColor.white.withAlphaComponent(0.86)
        picker.activeTintColor = .white
        picker.prioritizesVideoDevices = false
        return picker
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}

// MARK: - Low, mid and high frequency display
private struct AlbumPlaybackBars: View {
    @Environment(\.playerLayerHidden) private var layerHidden
    let snapshot: PlaybackSnapshot?
    let lyrics: LyricsDocument?
    let activeLineIndex: Int?
    let offsetMs: Double
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @State private var measured: [Double]?

    private var playing: Bool { snapshot?.isPlaying == true }
    private var animate: Bool { !layerHidden && playing && phase == .active && !reduceMotion }
    private var key: String {
        guard animate, let snapshot, snapshot.source == .appleMusic else { return "" }
        return snapshot.trackID + "|" + snapshot.title
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !animate || measured != nil)) { time in
            let pos = snapshot?.currentPosition(at: time.date, offsetMs: offsetMs) ?? 0
            let vocal = activeVocalEnergy(at: pos)
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(0..<3, id: \.self) { band in
                    RoundedRectangle(cornerRadius: 0.55, style: .continuous)
                        .frame(width: 3.5, height: PlaybackBars.height(
                            band: band, time: pos, vocal: vocal, measured: measured,
                            playing: playing, reduceMotion: reduceMotion))
                }
            }
            .frame(height: 18, alignment: .bottom)
            .foregroundStyle(coordinator.artworkImage == nil ? Color.white : coordinator.artworkPalette.playbackTint)
            .shadow(color: .black.opacity(0.38), radius: 1, y: 0.5)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.085), value: measured)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: playing)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: coordinator.artworkPalette)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(!playing ? "已暫停" : (measured == nil ? "播放節奏示意" : "低、中、高頻音訊分析"))
        .task(id: key) { await followLocalTrack() }
    }

    @MainActor private func followLocalTrack() async {
        measured = nil
        guard !key.isEmpty, let snapshot,
              let item = MPMusicPlayerController.systemMusicPlayer.nowPlayingItem,
              String(item.persistentID) == snapshot.trackID,
              !item.hasProtectedAsset, !item.isCloudItem, let url = item.assetURL,
              url.isFileURL || url.scheme == "ipod-library",
              let input = try? await LyricSpectrumInput(url: url) else { return }
        while !Task.isCancelled, let live = coordinator.snapshot,
              live.source == .appleMusic, live.trackID == snapshot.trackID, live.isPlaying {
            let values = await input.frame(at: live.currentPosition())
            guard !Task.isCancelled else { return }
            measured = values
            if values == nil { return }
            try? await Task.sleep(nanoseconds: 35_000_000)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(!playing ? "已暫停" : (measured == nil ? "播放節奏示意" : "低、中、高頻音訊分析"))
        .task(id: key) { await followLocalTrack() }
    }

    @MainActor private func followLocalTrack() async {
        measured = nil
        guard !key.isEmpty, let snapshot,
              let item = MPMusicPlayerController.systemMusicPlayer.nowPlayingItem,
              String(item.persistentID) == snapshot.trackID,
              !item.hasProtectedAsset, !item.isCloudItem, let url = item.assetURL,
              url.isFileURL || url.scheme == "ipod-library",
              let input = try? await LyricSpectrumInput(url: url) else { return }
        while !Task.isCancelled, let live = coordinator.snapshot,
              live.source == .appleMusic, live.trackID == snapshot.trackID, live.isPlaying {
            let values = await input.frame(at: live.currentPosition())
            guard !Task.isCancelled else { return }
            measured = values
            if values == nil { return }
            try? await Task.sleep(nanoseconds: 35_000_000)
        }
    }

    private func height(_ i: Int, _ t: Double, _ vocal: Double) -> CGFloat {
        guard playing else { return 2.4 }
        if reduceMotion { return CGFloat([8, 14, 19, 12, 7][i % 5]) }
        let value: Double
        if let measured {
            value = measured[i]
        } else {
            // Streaming metadata has no samples. Use three illustrative envelopes.
            let shift = Double(i % 5) * 0.54
            let shape = 1 - abs(Double(i % 5) - 2) * 0.115
            let wave = 0.5 + 0.5 * sin(t * 5.4 + shift)
            switch i / 5 {
            case 0:
                let swell = pow(0.5 + 0.5 * sin(t * 9.3 + 0.3 * shift), 2)
                value = shape * (0.14 + 0.60 * swell + 0.2 * wave)
            case 1:
                value = shape * (0.1 + vocal * (0.46 + 0.44 * wave))
            default:
                let sparkle = pow(0.5 + 0.5 * sin(t * 19 + shift), 3)
                value = shape * (0.08 + 0.24 * wave + 0.45 * sparkle * vocal)
            }
        }
        return 2.4 + CGFloat(value) * 25.6
    }

    /// Estimates current vocal presence from synced lyric / TTML word timing.
    /// Returns 0.15 during instrumental gaps, up to 1.0 when a word is actively sung.
    private func activeVocalEnergy(at pos: TimeInterval) -> Double {
        guard let lines = lyrics?.lines, let idx = activeLineIndex, lines.indices.contains(idx) else {
            return 0.42
        }
        let line = lines[idx]
        if !line.words.isEmpty {
            if let word = line.words.first(where: { pos >= $0.startTime && pos <= $0.endTime }) {
                let dur = max(0.08, word.endTime - word.startTime)
                let p = min(1.0, max(0.0, (pos - word.startTime) / dur))
                // Smooth attack-peak-decay syllable envelope
                return 0.50 + 0.50 * sin(p * .pi)
            }
            return 0.20
        }
        let nextStart = (idx + 1 < lines.count) ? lines[idx + 1].startTime : (line.startTime + 3.5)
        if pos >= line.startTime && pos <= nextStart {
            let dur = max(0.5, nextStart - line.startTime)
            let p = min(1.0, max(0.0, (pos - line.startTime) / dur))
            return 0.40 + 0.45 * (1.0 - p * 0.45)
        }
        return 0.18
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
        TimelineView(.animation(paused: !isPlaying)) { timeline in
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
struct AppleMusicMarqueeText: View {
    @Environment(\.playerLayerHidden) private var layerHidden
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

                    TimelineView(.animation(minimumInterval: 1.0 / 60, paused: layerHidden)) { timeline in
                        let elapsed = max(0, timeline.date.timeIntervalSince(startDate))
                        let phase = elapsed.truncatingRemainder(dividingBy: cycle)
                        let offsetX: CGFloat = phase < pauseDuration
                            ? 0
                            : -CGFloat(Self.marqueeProgress((phase - pauseDuration) / max(0.001, scrollDuration)) * distance)
                        // Fade the left edge smoothly at BOTH departure (0 -> 20pt) and deceleration arrival (distance-20pt -> distance),
                        // so the gradient dissolves seamlessly *during* deceleration instead of snapping off after stopping.
                        let distFromStart = Double(abs(offsetX))
                        let distToEnd = max(0.0, distance - distFromStart)
                        let edgeDist = min(distFromStart, distToEnd)
                        let rawEdge = min(1.0, max(0.0, edgeDist / 24.0))
                        let leftFadeProgress = rawEdge * rawEdge * (3.0 - 2.0 * rawEdge)
                        let leftStop = 0.055 * leftFadeProgress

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
                        .frame(width: w, alignment: .leading)
                        .clipped()
                        .mask(
                            LinearGradient(
                                stops: [
                                    .init(color: Color.black.opacity(1.0 - leftFadeProgress), location: 0.0),
                                    .init(color: .black, location: max(0.001, leftStop)),
                                    .init(color: .black, location: 0.88),
                                    .init(color: .clear, location: 1.0)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                    }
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


// MARK: - Shared transport and Up Next
private struct PlayerTransport: View {
    @Environment(AppCoordinator.self) private var coordinator
    var compact = false

    var body: some View {
        let playing = coordinator.snapshot?.isPlaying == true
        HStack(spacing: compact ? 20 : 32) {
            Button {
                coordinator.appleMusic.previousTrack()
            } label: {
                Image(systemName: "backward.fill").frame(width: 48, height: 48)
            }
            .accessibilityLabel("上一首")
            Button {
                coordinator.appleMusic.togglePlayPause()
            } label: {
                Image(systemName: playing ? "pause.fill" : "play.fill")
                    .font(.system(size: compact ? 23 : 29, weight: .bold))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: compact ? 48 : 64, height: compact ? 48 : 64)
                    .lfLiquidGlass(in: Circle())
            }
            .accessibilityLabel(playing ? "暫停" : "播放")
            Button {
                coordinator.appleMusic.nextTrack()
            } label: {
                Image(systemName: "forward.fill").frame(width: 48, height: 48)
            }
            .accessibilityLabel("下一首")
        }
        .font(.system(size: compact ? 19 : 25, weight: .semibold))
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
    }
}

private struct AppleMusicQueueSheet: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    let openMusicApp: () -> Void
    let toggleLandscape: () -> Void

    private var hasControls: Bool { coordinator.selectedSource == .appleMusic }

    var body: some View {
        let palette = coordinator.artworkPalette
        let dark = colorScheme == .dark
        VStack(spacing: 12) {
            currentSong
            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 14) {
                    if hasControls { modes }
                    if hasControls && !coordinator.isShuffleEnabled && !coordinator.upNextQueue.isEmpty {
                        Text("接下來播放")
                            .font(.title3.bold())
                            .accessibilityAddTraits(.isHeader)
                        Text("依專輯曲序預覽，實際順序以 Apple Music 為準。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        ForEach(Array(coordinator.upNextQueue.enumerated()), id: \.offset) { index, item in
                            trackRow(item, index: index)
                        }
                    } else {
                        Text(hasControls && coordinator.isShuffleEnabled
                             ? "隨機播放中，請到 Apple Music 確認下一首。"
                             : "請到播放中的音樂 App 查看完整待播清單。")
                            .font(.subheadline).foregroundStyle(.secondary)
                            .padding(.top, 14)
                    }
                    sourceButton.frame(maxWidth: .infinity).padding(.vertical, 12)
                }
                .padding(.vertical, 18)
            }
            .mask(LinearGradient(stops: [
                .init(color: .clear, location: 0), .init(color: .black, location: 0.035),
                .init(color: .black, location: 0.95), .init(color: .clear, location: 1)
            ], startPoint: .top, endPoint: .bottom))
            if hasControls {
                VStack(spacing: 6) {
                    if let snap = coordinator.snapshot, snap.duration > 0 {
                        PlaybackProgressBar(snapshot: snap) { coordinator.seek(to: $0) }
                    }
                    PlayerTransport(compact: true)
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 6)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 24)
        .background {
            ZStack {
                dark ? palette.base : LFDesign.canvas
                LinearGradient(colors: [palette.accent.opacity(dark ? 0.46 : 0.16),
                                        .clear, palette.secondary.opacity(dark ? 0.32 : 0.10)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            .ignoresSafeArea()
        }
    }

    private var currentSong: some View {
        HStack(spacing: 12) {
            if let image = coordinator.artworkImage {
                Image(uiImage: image).resizable().scaledToFill()
                    .frame(width: 56, height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                ServiceBrandIcon(source: coordinator.selectedSource, size: 40)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(coordinator.snapshot?.title ?? "等待播放音樂").font(.headline)
                Text(coordinator.snapshot?.artist ?? coordinator.selectedSource.rawValue)
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            LFGlassContainer(spacing: 10) {
                HStack(spacing: 10) {
                    Button(action: toggleLandscape) {
                        Image(systemName: "rectangle.landscape.rotate").frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("切換橫向模式")
                    .lfLiquidGlass(in: Circle())
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("關閉待播清單")
                    .lfLiquidGlass(in: Circle())
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var modes: some View {
        LFGlassContainer(spacing: 10) {
            HStack(spacing: 10) {
                mode("隨機播放", icon: "shuffle", active: coordinator.isShuffleEnabled) {
                    coordinator.toggleShuffle()
                }
                mode(coordinator.repeatMode == .one ? "單曲重複" : "重複播放",
                     icon: coordinator.repeatMode == .one ? "repeat.1" : "repeat",
                     active: coordinator.repeatMode != .off) {
                    coordinator.cycleRepeatMode()
                }
            }
        }
    }

    private func mode(_ title: String, icon: String, active: Bool,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(active ? LFDesign.inverseLabel : Color.primary)
                .background(active ? Color.primary : Color.clear, in: Capsule())
        }
        .buttonStyle(.plain)
        .lfLiquidGlass(in: Capsule())
        .accessibilityValue(active ? "開啟" : "關閉")
    }

    private var sourceButton: some View {
        let app = coordinator.selectedSource.playbackApp
        return Button {
            dismiss()
            openMusicApp()
        } label: {
            HStack {
                ServiceBrandIcon(source: app, size: 20)
                Text("前往 \(app.rawValue)").font(.subheadline.weight(.semibold))
                Image(systemName: "arrow.up.right").font(.footnote)
            }
            .padding(.horizontal, 12).padding(.vertical, 4)
        }
        .lfOfficialGlassButton(controlSize: .regular)
    }

    private func trackRow(_ item: UpNextTrackInfo, index: Int) -> some View {
        HStack(spacing: 12) {
            Group {
                if let data = item.artworkData, let image = UIImage(data: data) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    AsyncImage(url: item.artworkURL) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFill()
                        } else {
                            Color.primary.opacity(0.08).overlay { Image(systemName: "music.note") }
                        }
                    }
                }
            }
            .frame(width: 46, height: 46)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title).font(.body.weight(.medium))
                Text(item.artist).font(.subheadline).foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            if index == 0 {
                Button { coordinator.appleMusic.nextTrack() } label: {
                    Image(systemName: "forward.end.fill")
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("播放 Apple Music 佇列的下一首")
            } else {
                Text("\(index + 1)").font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                    .frame(width: 44)
            }
        }
    }
}

// Keep the artwork visible behind the text even on a light system. Reuse the
// pre-blurred thumbnail; only the transforms and the soft light move per frame.
private struct AlbumLyricBackground: View {
    let artwork: UIImage?
    let palette: ArtworkPalette
    let size: CGSize
    let moving: Bool

    @Environment(\.colorSchemeContrast) private var contrast
    @State private var elapsed: TimeInterval = 0
    @State private var startedAt: Date?

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !moving)) { tick in
            let time = elapsed + (startedAt.map { max(0, tick.date.timeIntervalSince($0)) } ?? 0)
            let width = max(size.width, 1)
            let height = max(size.height, 1)
            let diagonal = hypot(width, height)
            let shade = palette.lyricShade + (contrast == .increased ? 0.16 : 0)

            ZStack {
                LinearGradient(colors: [palette.primary, palette.secondary, palette.base],
                               startPoint: .topLeading, endPoint: .bottomTrailing)

                if let artwork {
                    // Leave enough image beyond every edge even in landscape.
                    Image(uiImage: artwork)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: diagonal * 1.20, height: diagonal * 1.20)
                        .rotationEffect(.degrees(7 * time))
                        .offset(x: width * 0.08 * CGFloat(sin(time * 0.34)),
                                y: height * 0.08 * CGFloat(cos(time * 0.27)))
                        .opacity(0.80)
                }

                RadialGradient(colors: [palette.accent.opacity(0.34), .clear],
                               center: UnitPoint(x: 0.5 + 0.38 * sin(time * 0.43),
                                                 y: 0.4 + 0.27 * cos(time * 0.33)),
                               startRadius: 0, endRadius: diagonal * 0.60)
                LinearGradient(stops: [
                    .init(color: .black.opacity(shade + 0.04), location: 0),
                    .init(color: .black.opacity(shade), location: 0.38),
                    .init(color: .black.opacity(shade + 0.08), location: 0.70),
                    .init(color: .black.opacity(shade + 0.33), location: 1)
                ], startPoint: .top, endPoint: .bottom)
            }
            .frame(width: width, height: height)
            .animation(.easeInOut(duration: 0.65), value: palette)
        }
        .onChange(of: moving, initial: true) { _, running in
            let now = Date()
            if let startedAt { elapsed += max(0, now.timeIntervalSince(startedAt)) }
            startedAt = running ? now : nil
        }
    }
}

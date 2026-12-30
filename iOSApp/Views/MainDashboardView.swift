import SwiftData
import SwiftUI

// MARK: - Design Tokens (4pt Grid + Neutral Surface Hierarchy + Official iOS 26 Liquid Glass)
enum LFDesign {
    static let canvas = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.06, green: 0.06, blue: 0.07, alpha: 1)
            : UIColor(red: 0.973, green: 0.969, blue: 0.969, alpha: 1) // #F8F7F7
    })

    static let surface = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.11, green: 0.11, blue: 0.12, alpha: 1)
            : UIColor(red: 0.988, green: 0.988, blue: 0.988, alpha: 1) // #FCFCFC
    })

    static let hairline = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor.white.withAlphaComponent(0.08)
            : UIColor(red: 0.925, green: 0.925, blue: 0.925, alpha: 1) // #ECECEC
    })

    static let subtleFill = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor.white.withAlphaComponent(0.06)
            : UIColor(red: 0.945, green: 0.945, blue: 0.945, alpha: 1) // #F1F1F1
    })

    static let accent = adaptive(light: 0xAA481C, dark: 0xFF9867)
    static let connected = adaptive(light: 0x12713F, dark: 0x53DC88)
    static let destructive = adaptive(light: 0xC3222F, dark: 0xFF7B80)
    static let inverseLabel = adaptive(light: 0xFFFFFF, dark: 0x121212)

    private static func adaptive(light: Int, dark: Int) -> Color {
        Color(UIColor { traits in
            let rgb = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((rgb >> 16) & 255) / 255,
                           green: CGFloat((rgb >> 8) & 255) / 255,
                           blue: CGFloat(rgb & 255) / 255, alpha: 1)
        })
    }

    /// Active tint for the native iOS 26 Liquid Glass TabView
    static let tabActiveTint = adaptive(light: 0x075CC5, dark: 0x69B8FF)

    /// Neutral slate ink used for layered semi-transparent micro-glass shadows
    static let shadowPrimary = Color(red: 0.133, green: 0.149, blue: 0.188)
    static let shadowSecondary = Color(red: 0.125, green: 0.137, blue: 0.192)

    /// Unified spring motion recipe (stiffness 300, damping 26)
    static let chipSpring = Animation.interpolatingSpring(stiffness: 300, damping: 26)

    /// Lumen unified easing curve: cubic-bezier(0.22, 0.8, 0.2, 1)
    static let lumenEase = Animation.timingCurve(0.22, 0.8, 0.2, 1.0, duration: 0.34)

    /// Emil Kowalski responsive control curve: cubic-bezier(0.23, 1, 0.32, 1)
    static let emilEaseOut = Animation.timingCurve(0.23, 1.0, 0.32, 1.0, duration: 0.16)

    // Strict 4pt spacing grid
    static let outerPadding: CGFloat = 16
    static let cardPadding: CGFloat = 16
    static let cardRadius: CGFloat = 20
    static let sectionSpacing: CGFloat = 16
}

private struct LFCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let isDark = colorScheme == .dark
        content
            .padding(LFDesign.cardPadding)
            .background(
                RoundedRectangle(cornerRadius: LFDesign.cardRadius, style: .continuous)
                    .fill(LFDesign.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: LFDesign.cardRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: isDark ? .white.opacity(0.08) : .white.opacity(0.85), location: 0.0),
                                .init(color: LFDesign.hairline.opacity(0.8), location: 0.35),
                                .init(color: LFDesign.hairline.opacity(0.6), location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.6
                    )
            )
            // Multi-layer micro-elevation: contact shadow + soft lift
            .shadow(
                color: .black.opacity(isDark ? 0.24 : 0.05),
                radius: 1.1,
                x: 0,
                y: 1
            )
            .shadow(
                color: LFDesign.shadowPrimary.opacity(isDark ? 0.32 : 0.06),
                radius: 10,
                x: 0,
                y: 4
            )
    }
}

private extension View {
    func lfCard() -> some View { modifier(LFCardModifier()) }
}

private enum DashboardBottomTab: Int, CaseIterable, Identifiable {
    case home
    case settings

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .home: return "主頁"
        case .settings: return "設定"
        }
    }

    var icon: String {
        switch self {
        case .home: return "house"
        case .settings: return "gearshape"
        }
    }
}

struct MainDashboardView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.openURL) private var openURL

    @AppStorage(AppAppearance.storageKey) private var appearance: AppAppearance = .system
    @AppStorage(RadioPalette.key) private var radioRGB = RadioPalette.original
    private var palette: RadioPalette { RadioPalette(radioRGB) }
    @State private var activeBottomTab: DashboardBottomTab = .home

    @State private var showFullScreen = false
    @State private var didAutoOpenFullScreen = false
    @State private var showSearchSheet = false
    @State private var isBioExpanded = false
    @State private var networkTelemetry = NetworkTelemetryMonitor.shared
    @State private var artistService = ArtistInfoService.shared

    var body: some View {
        ZStack {
            homeTabContent
                .opacity(activeBottomTab == .home ? 1 : 0)
                .allowsHitTesting(activeBottomTab == .home)
                .accessibilityHidden(activeBottomTab != .home)
            if activeBottomTab == .settings {
                SettingsAndPaywallView(appearance: $appearance, embeddedInTab: true)
                    .environment(coordinator)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack {
                cornerButton(.home)
                Spacer(minLength: 16)
                cornerButton(.settings)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 6)
        }
        .tint(LFDesign.tabActiveTint)
        .onAppear {
            coordinator.attachModelContext(modelContext)
            coordinator.startMonitoring()
            networkTelemetry.start()
            refreshArtistProfile()
            if coordinator.openFullScreenOnLaunch && !didAutoOpenFullScreen {
                didAutoOpenFullScreen = true
                showFullScreen = true
            }
        }
        .onChange(of: coordinator.snapshot?.artist) { _, _ in
            isBioExpanded = false
            refreshArtistProfile()
        }
        .onChange(of: coordinator.snapshot?.title) { _, _ in
            refreshArtistProfile()
        }
        .onChange(of: coordinator.snapshot?.album) { _, _ in
            refreshArtistProfile()
        }
        .fullScreenCover(isPresented: $showFullScreen) {
            FullScreenLyricsView(appScheme: colorScheme)
                .environment(coordinator)
        }
        .sheet(isPresented: $showSearchSheet) {
            ManualLyricSearchSheet()
                .environment(coordinator)
                .preferredColorScheme(appearance.colorScheme)
        }
        .preferredColorScheme(appearance.colorScheme)
    }

    private func cornerButton(_ tab: DashboardBottomTab) -> some View {
        let selected = activeBottomTab == tab
        return Button {
            guard !selected else { return }
            UISelectionFeedbackGenerator().selectionChanged()
            activeBottomTab = tab
        } label: {
            HStack(spacing: 7) {
                Image(systemName: selected ? tab.icon + ".fill" : tab.icon)
                Text(tab.title)
            }
            .font(.system(size: 16, weight: selected ? .bold : .medium))
            .foregroundStyle(selected ? LFDesign.tabActiveTint : Color.primary)
            .frame(minWidth: 84, minHeight: 44)
            .contentShape(Capsule())
        }
        .lfOfficialGlassButton(controlSize: .regular)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func refreshArtistProfile() {
        artistService.update(
            artist: coordinator.snapshot?.artist,
            title: coordinator.snapshot?.title,
            album: coordinator.snapshot?.album
        )
    }

    private var homeTabContent: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: LFDesign.sectionSpacing) {
                    headerRow
                    retroRadioPlayerCard.zIndex(1)
                    artistDiscoverySection.contentShape(Rectangle())
                }
                .padding(.horizontal, LFDesign.outerPadding)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .background(LFDesign.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .alert("收音機播放控制", isPresented: Binding(
                get: { coordinator.radioNotice != nil && !showFullScreen },
                set: { if !$0 { coordinator.radioNotice = nil } }
            )) {
                Button("好", role: .cancel) { coordinator.radioNotice = nil }
            } message: {
                Text(coordinator.radioNotice ?? "")
            }
        }
    }

    private static func formatTime(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    // MARK: - AurisMUSIC header
    private var brandTile: some View {
        let tile = RoundedRectangle(cornerRadius: 10, style: .continuous)
        let coral = Color(red: 1, green: 0.34, blue: 0.38)
        let ruby = Color(red: 0.87, green: 0.01, blue: 0.21)
        return ZStack {
            tile.fill(LinearGradient(colors: [coral, .pink, ruby],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            tile.fill(LinearGradient(colors: [.white.opacity(0.20), .clear],
                                     startPoint: .top, endPoint: .center))
            HStack(alignment: .center, spacing: 2) {
                Capsule().frame(width: 2.5, height: 8)
                Capsule().frame(width: 2.5, height: 15)
                Image(systemName: "music.note")
                    .font(.system(size: 23, weight: .bold))
            }
            .foregroundStyle(.white)
            .shadow(color: ruby.opacity(0.55), radius: 1, y: 1)
            tile.strokeBorder(LinearGradient(colors: [.white.opacity(0.70), .white.opacity(0.08),
                                                     .white.opacity(0.32)],
                                            startPoint: .topLeading, endPoint: .bottomTrailing),
                              lineWidth: 1)
        }
        .frame(width: 42, height: 42)
        .shadow(color: ruby.opacity(0.24), radius: 5, y: 3)
        .accessibilityHidden(true)
    }

    private var headerRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                brandTitle.fixedSize()
                Spacer(minLength: 0)
                networkBadge.fixedSize()
            }
            VStack(alignment: .leading, spacing: 10) {
                brandTitle
                networkBadge
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 4)
    }

    private var brandTitle: some View {
        let isPlaying = coordinator.snapshot?.isPlaying == true
        return HStack(spacing: 9) {
            brandTile
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text("Auris")
                        .font(.system(size: 23, weight: .bold))
                        .foregroundStyle(.primary)
                    Text("MUSIC")
                        .font(.system(size: 21, weight: .heavy))
                        .foregroundStyle(colorScheme == .dark
                            ? Color(red: 1, green: 0.40, blue: 0.49)
                            : Color(red: 0.77, green: 0.02, blue: 0.20))
                }
                .kerning(-0.6)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("AurisMUSIC")
                HStack(spacing: 6) {
                    ServiceBrandIcon(source: coordinator.selectedSource, size: 18)
                    Text(isPlaying ? "\(coordinator.selectedSource.rawValue) 同步中" : "\(coordinator.selectedSource.rawValue) 待命中")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(isPlaying ? LFDesign.accent : .secondary)
                        .contentTransition(.opacity)
                        .animation(LFDesign.chipSpring, value: isPlaying)
                }
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.85)
    }

    private var networkBadge: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            networkTelemetry.measureLatency()
        } label: {
            VStack(alignment: .trailing, spacing: 2) {
                HStack(spacing: 4) {
                    Image(systemName: networkTelemetry.connectionKind.iconName)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(networkTelemetry.connectionKind == .offline ? LFDesign.destructive : .primary.opacity(0.78))
                    Text(networkTelemetry.connectionKind.rawValue)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.primary.opacity(0.86))
                    if let ms = networkTelemetry.latencyMs {
                        Text("·")
                            .foregroundStyle(.secondary)
                        Text("\(ms) ms")
                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                            .foregroundStyle(networkTelemetry.latencyColor)
                            .contentTransition(.numericText())
                    } else if networkTelemetry.connectionKind != .offline {
                        Text("…")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                }
                Text("歌詞流量 \(networkTelemetry.formattedTraffic)")
                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .lfLiquidGlass(in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(LFChipPressButtonStyle())
        .accessibilityLabel("網路連線狀態與延遲，點擊重新測速")
    }

    // MARK: - Retro Radio Hardware Card (Broken into clean subviews for fast Swift type-checking)
    private var retroRadioPlayerCard: some View {
        let isPlaying = coordinator.snapshot?.isPlaying == true

        return VStack(spacing: 16) {
            radioDisplayWindow(isPlaying: isPlaying)

            Rectangle()
                .fill(palette.legend.color.opacity(0.16))
                .frame(height: 0.8)
                .padding(.horizontal, 4)

            radioHardwareDeck(isPlaying: isPlaying)
                .zIndex(2)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(palette.shell.color).allowsHitTesting(false))
        .overlay(radioChassisBorder.allowsHitTesting(false))
        .shadow(
            color: Color.black.opacity(colorScheme == .dark ? 0.45 : 0.20),
            radius: 16,
            x: 0,
            y: 10
        )
    }

    private var radioChassisBorder: some View {
        RoundedRectangle(cornerRadius: 24, style: .continuous)
            .strokeBorder(
                LinearGradient(
                    colors: [Color.white.opacity(0.14), Color.white.opacity(0.03), Color.black.opacity(0.35)],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: 1.0
            )
    }

    private func radioDisplayWindow(isPlaying: Bool) -> some View {
        let screenBase = palette.display.color
        return TimelineView(.periodic(from: .now, by: 0.5)) { timeline in
            let elapsed = computeElapsed(at: timeline.date)
            let progress = computeProgress(elapsed: elapsed)

            VStack(alignment: .leading, spacing: 12) {
                radioTopRow(isPlaying: isPlaying, elapsed: elapsed)
                radioLyricsPanel
                radioProgressBar(progress: progress, isPlaying: isPlaying)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(screenBase)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.13), lineWidth: 0.7)
                    .allowsHitTesting(false)
            }
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .onTapGesture {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                showFullScreen = true
            }
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("開啟全螢幕提詞機")
        }
    }

    private func computeElapsed(at date: Date) -> TimeInterval {
        guard let snap = coordinator.snapshot else { return 0 }
        return min(max(0, snap.duration), max(0, snap.currentPosition(at: date, offsetMs: 0)))
    }

    private func computeProgress(elapsed: TimeInterval) -> Double {
        guard let snap = coordinator.snapshot, snap.duration > 0 else { return 0 }
        return min(1, max(0, elapsed / snap.duration))
    }

    private func radioTopRow(isPlaying: Bool, elapsed: TimeInterval) -> some View {
        HStack(alignment: .top, spacing: 12) {
            radioArtworkThumb

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: "opticaldisc.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isPlaying ? Color.white.opacity(0.92) : Color.white.opacity(0.55))
                    Text(isPlaying ? "正在播放" : (coordinator.snapshot != nil ? "已暫停" : "等待播放"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.86))
                        .contentTransition(.opacity)
                    Spacer(minLength: 4)
                    if let snap = coordinator.snapshot, snap.duration > 0 {
                        Text("\(Self.formatTime(elapsed)) / \(Self.formatTime(snap.duration))")
                            .font(.system(size: 11, weight: .medium).monospacedDigit())
                            .foregroundStyle(Color.white.opacity(0.84))
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    AppleMusicMarqueeText(
                        text: coordinator.snapshot?.title ?? "等待播放音樂",
                        font: .system(size: 18, weight: .semibold),
                        color: Color.white
                    )
                    .frame(height: 22)

                    AppleMusicMarqueeText(
                        text: coordinator.snapshot?.artist ?? coordinator.statusMessage,
                        font: .system(size: 14, weight: .regular),
                        color: Color.white.opacity(0.84)
                    )
                    .frame(height: 20)
                }
                .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var radioArtworkThumb: some View {
        Group {
            if let art = coordinator.artworkImage {
                Image(uiImage: art)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    Color.white.opacity(0.08)
                    Image(systemName: "music.note")
                        .font(.system(size: 26, weight: .medium))
                        .foregroundStyle(.white.opacity(0.84))
                }
            }
        }
        .frame(width: 88, height: 88)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.6)
        )
        .shadow(color: .black.opacity(0.32), radius: 6, y: 3)
    }

    private var radioLyricsPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("即時歌詞")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.84))
                Spacer()
                if coordinator.selectedSource == .spotify && !coordinator.spotify.isConnected {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        activeBottomTab = .settings
                    } label: {
                        Text("連結 Spotify")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .lfOfficialGlassProminentButton(tint: LFDesign.accent, controlSize: .mini)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(coordinator.currentLineText ?? (coordinator.isMarkedInstrumental ? "純音樂模式" : "開始播放後會顯示同步歌詞"))
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.95))
                    .lineSpacing(3)
                    .lineLimit(2)
                    .minimumScaleFactor(0.84)
                    .contentTransition(.opacity)

                if let translated = coordinator.currentTranslatedText, !translated.isEmpty {
                    Text(translated)
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(Color.white.opacity(0.84))
                        .lineLimit(2)
                        .minimumScaleFactor(0.88)
                        .contentTransition(.opacity)
                }
            }
            .animation(LFDesign.chipSpring, value: coordinator.currentLineText)
            .frame(maxWidth: .infinity, minHeight: 72, maxHeight: 72, alignment: .topLeading)
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.black.opacity(0.24))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.07), lineWidth: 0.5)
            )
        }
    }

    private func radioProgressBar(progress: Double, isPlaying: Bool) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.12))
                    .frame(height: 3)
                Capsule()
                    .fill(Color.white.opacity(isPlaying ? 0.98 : 0.82))
                    .frame(width: max(0, geo.size.width * progress), height: 3)
            }
        }
        .frame(height: 3)
    }

    private func radioHardwareDeck(isPlaying: Bool) -> some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(spacing: 4) {
                ForEach(0..<7, id: \.self) { _ in
                    Capsule()
                        .fill(palette.legend.color.opacity(0.37))
                        .frame(height: 3.2)
                        .overlay(
                            Capsule()
                                .stroke(Color.white.opacity(0.06), lineWidth: 0.4)
                        )
                }
            }
            .frame(minWidth: 22, idealWidth: 54, maxWidth: 64)
            .padding(.bottom, 1)
            .accessibilityHidden(true)

            HStack(spacing: 8) {
                key(.shuffle, "SHUFFLE", "shuffle", coordinator.isShuffleEnabled ? "關閉隨機播放" : "開啟隨機播放",
                    active: coordinator.isShuffleEnabled)
                key(.playPause, isPlaying ? "PAUSE" : "PLAY", isPlaying ? "pause.fill" : "play.fill",
                    isPlaying ? "暫停播放" : "開始播放", active: isPlaying)
                key(.previous, "PREV", "backward.fill", "上一首")
                key(.next, "NEXT", "forward.fill", "下一首")
            }
            .frame(maxWidth: .infinity)
            .layoutPriority(1)
        }
    }

    private func key(_ command: RadioCommand, _ legend: String, _ symbol: String,
                     _ title: String, active: Bool = false) -> some View {
        RadioKey(palette: palette, legend: legend, symbol: symbol, active: active,
                 hasLight: command == .shuffle || command == .playPause, title: title,
                 action: { coordinator.performRadioAction(command) })
    }

    // MARK: - Live Artist Discovery Cards (Spotify-style: 藝人簡介 / 提供者 / 熱門作品 / 佇列中下一首)
    @ViewBuilder
    private var artistDiscoverySection: some View {
        if let snap = coordinator.snapshot, !snap.artist.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            VStack(spacing: LFDesign.sectionSpacing) {
                artistProfileCard(info: artistService.currentInfo, fallbackArtist: snap.artist)
                trackCreditsCard(info: artistService.currentInfo, snapshot: snap)
                if let releases = artistService.currentInfo?.topReleases, !releases.isEmpty {
                    topReleasesCard(releases: releases, artistName: artistService.currentInfo?.artistName ?? snap.artist)
                }
                upNextCard
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "person.wave.2.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(LFDesign.accent)
                    Text("藝人資訊偵測")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.primary)
                }
                Text("開始播放音樂後，這裡會自動偵測並顯示目前歌手的藝人簡介、提供者、熱門作品與佇列中下一首。")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .lineSpacing(3)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .lfCard()
        }
    }

    private func artistProfileCard(info: ArtistProfileInfo?, fallbackArtist: String) -> some View {
        let displayName = info?.artistName ?? fallbackArtist
        return VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                Group {
                    if let portraitURL = info?.portraitURL {
                        AsyncImage(url: portraitURL) { phase in
                            switch phase {
                            case .success(let img):
                                img.resizable().aspectRatio(contentMode: .fill)
                            default:
                                fallbackHeroImage
                            }
                        }
                    } else {
                        fallbackHeroImage
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 208)
                .clipped()
                .contentShape(Rectangle())
                .overlay(
                    LinearGradient(
                        stops: [
                            .init(color: .black.opacity(0.45), location: 0.0),
                            .init(color: .clear, location: 0.35),
                            .init(color: .black.opacity(0.28), location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

                HStack {
                    Text("藝人簡介")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.5), radius: 4, y: 1)
                    Spacer()
                    if artistService.isLoading {
                        ProgressView()
                            .tint(.white)
                            .scaleEffect(0.8)
                    }
                }
                .padding(16)
            }
            .allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(displayName)
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 15))
                                .foregroundStyle(Color(red: 0.28, green: 0.78, blue: 0.56))
                        }

                        if let genre = info?.genre {
                            Text(genre)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(LFDesign.accent)
                                .lfInfoBadge(tint: LFDesign.accent)
                        } else if artistService.isLoading {
                            Text("正在讀取藝人資料…")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }
                    }

                    Spacer(minLength: 4)

                    if let targetURL = info?.appleMusicURL ?? info?.wikiURL {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            openURL(targetURL)
                        } label: {
                            Text(info?.appleMusicURL != nil ? "藝人頁" : "維基")
                                .font(.system(size: 12, weight: .semibold))
                                .padding(.horizontal, 4)
                                .padding(.vertical, 2)
                        }
                        .lfOfficialGlassButton(controlSize: .small)
                    }
                }

                if let bio = info?.bio, !bio.isEmpty {
                    Text(bio)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .lineSpacing(3.5)
                        .lineLimit(isBioExpanded ? nil : 3)
                        .onTapGesture {
                            withAnimation(LFDesign.chipSpring) {
                                isBioExpanded.toggle()
                            }
                        }
                }
            }
            .padding(16)
        }
        .background(
            RoundedRectangle(cornerRadius: LFDesign.cardRadius, style: .continuous)
                .fill(LFDesign.surface)
        )
        .clipShape(RoundedRectangle(cornerRadius: LFDesign.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: LFDesign.cardRadius, style: .continuous)
                .strokeBorder(LFDesign.hairline, lineWidth: 0.6)
        )
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.24 : 0.05), radius: 1.1, x: 0, y: 1)
        .shadow(color: LFDesign.shadowPrimary.opacity(colorScheme == .dark ? 0.32 : 0.06), radius: 10, x: 0, y: 4)
    }

    @ViewBuilder
    private var fallbackHeroImage: some View {
        if let art = coordinator.artworkImage {
            Image(uiImage: art)
                .resizable()
                .aspectRatio(contentMode: .fill)
        } else {
            LinearGradient(
                colors: [coordinator.artworkPalette.accent.opacity(0.6), coordinator.artworkPalette.base],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .overlay {
                Image(systemName: "person.fill")
                    .font(.system(size: 46))
                    .foregroundStyle(.white.opacity(0.35))
            }
        }
    }

    private func trackCreditsCard(info: ArtistProfileInfo?, snapshot: PlaybackSnapshot) -> some View {
        let primaryArtist = info?.artistName ?? snapshot.artist
        let albumDisplay = info?.albumName ?? snapshot.album
        let yearAndGenre = [info?.releaseYear.map { "\($0) 年發行" }, info?.genre]
            .compactMap { $0 }
            .joined(separator: " · ")

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("提供者")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.primary)
                Spacer()
                if let year = info?.releaseYear {
                    Text(year)
                        .font(.system(size: 12, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lfInfoBadge(tint: .secondary)
                }
            }

            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(primaryArtist)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text("主要藝人")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if let url = info?.workURL ?? ArtistInfoService.searchWorkURL(artist: primaryArtist, title: snapshot.title) {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        openURL(url)
                    } label: {
                        Text("查看作品")
                            .font(.system(size: 12, weight: .semibold))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 2)
                    }
                    .lfOfficialGlassButton(controlSize: .small)
                }
            }

            if let featured = info?.featuredArtists, !featured.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text(featured.joined(separator: "、"))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text("合作藝人")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }

            if !albumDisplay.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text(albumDisplay)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                    Text(yearAndGenre.isEmpty ? "收錄專輯" : "收錄專輯 · \(yearAndGenre)")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }

            if let copyright = info?.copyright, !copyright.isEmpty {
                Text(copyright)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lfCard()
    }

    private func topReleasesCard(releases: [ArtistReleaseItem], artistName: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("\(artistName) 的熱門作品")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer()
                Text("Apple Music")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            ForEach(releases) { item in
                Button {
                    if let url = item.storeURL {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        openURL(url)
                    }
                } label: {
                    HStack(spacing: 12) {
                        Group {
                            if let artURL = item.artworkURL {
                                AsyncImage(url: artURL) { phase in
                                    if let img = phase.image {
                                        img.resizable().aspectRatio(contentMode: .fill)
                                    } else {
                                        LFDesign.subtleFill.overlay {
                                            Image(systemName: "music.note").foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            } else {
                                LFDesign.subtleFill.overlay {
                                    Image(systemName: "music.note").foregroundStyle(.secondary)
                                }
                            }
                        }
                        .frame(width: 48, height: 48)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.title)
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Text(item.subtitle)
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        if item.storeURL != nil {
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(LFChipPressButtonStyle())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lfCard()
    }

    private var upNextCard: some View {
        let nextTrack = coordinator.upNextQueue.first
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("佇列中下一首")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.primary)
                Spacer()
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    showFullScreen = true
                } label: {
                    Text("開啟播放器")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(LFChipPressButtonStyle())
            }

            if let nextTrack {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    coordinator.nextTrack()
                } label: {
                    HStack(spacing: 12) {
                        Group {
                            if let data = nextTrack.artworkData, let img = UIImage(data: data) {
                                Image(uiImage: img).resizable().aspectRatio(contentMode: .fill)
                            } else if let url = nextTrack.artworkURL {
                                AsyncImage(url: url) { phase in
                                    if let img = phase.image {
                                        img.resizable().aspectRatio(contentMode: .fill)
                                    } else {
                                        LFDesign.subtleFill.overlay {
                                            Image(systemName: "music.note").foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            } else {
                                LFDesign.subtleFill.overlay {
                                    Image(systemName: "music.note").foregroundStyle(.secondary)
                                }
                            }
                        }
                        .frame(width: 48, height: 48)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                        VStack(alignment: .leading, spacing: 4) {
                            Text(nextTrack.title)
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Text(nextTrack.artist)
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        Image(systemName: "forward.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(LFChipPressButtonStyle())
            } else {
                Text(coordinator.isShuffleEnabled ? "隨機播放中，下一首將由音樂 App 即時決定。" : "目前沒有偵測到待播清單下一首。")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lfCard()
    }
}

/// Auto-fills cleaned title & artist so users never have to retype manually.
struct ManualLyricSearchSheet: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss

    @State private var queryTitle: String = ""
    @State private var queryArtist: String = ""
    @State private var isSearching = false

    var body: some View {
        NavigationStack {
            List {
                Section("搜尋條件（已自動清理歌名）") {
                    TextField("歌名", text: $queryTitle)
                    TextField("歌手", text: $queryArtist)
                    Button {
                        isSearching = true
                        Task {
                            await coordinator.manualSearch(title: queryTitle, artist: queryArtist)
                            isSearching = false
                        }
                    } label: {
                        if isSearching {
                            ProgressView()
                        } else {
                            Text("搜尋歌詞版本")
                        }
                    }
                }

                Section("曲目設定") {
                    Toggle("標記為純音樂（未來不再自動搜尋）", isOn: Binding(
                        get: { coordinator.isMarkedInstrumental },
                        set: { coordinator.markCurrentTrackInstrumental($0) }
                    ))
                    .tint(LFDesign.accent)
                }

                Section("候選版本（已依片長誤差排序）") {
                    ForEach(coordinator.candidateLyrics, id: \.id) { doc in
                        Button {
                            coordinator.selectCandidateLyric(doc)
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("\(doc.trackTitle) — \(doc.artist)")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.primary)
                                Text("\(doc.sourceName) · \(doc.isSynced ? "逐句同步" : "純文字")")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("切換歌詞")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .onAppear {
                if let snap = coordinator.snapshot {
                    queryTitle = TitleNormalizer.clean(snap.title)
                    queryArtist = TitleNormalizer.clean(snap.artist)
                }
            }
        }
    }
}

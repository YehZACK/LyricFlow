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

    @Namespace private var playerZoom
    @Environment(\.accessibilityReduceMotion) private var reducePlayerMotion
    @State private var playerEntry: PlayerEntry?
    @State private var didAutoOpenFullScreen = false
    @State private var showSearchSheet = false
    @State private var isBioExpanded = false
    @Environment(\.scenePhase) private var dashboardPhase
    @State private var showNetworkDetails = false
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
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Scroll underneath the two lenses. The inset reserves their measured
        // height at the end of each scroll view without painting a footer.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack {
                cornerButton(.home)
                Spacer(minLength: 16)
                cornerButton(.settings)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .fixedSize(horizontal: false, vertical: true)
        }
        .background(LFDesign.canvas.ignoresSafeArea())
        .task(id: homeVisible) {
            if homeVisible { await networkTelemetry.sampleWhileVisible() }
        }
        .tint(LFDesign.tabActiveTint)
        .onAppear {
            coordinator.attachModelContext(modelContext)
            coordinator.startMonitoring()
            networkTelemetry.start()
            refreshArtistProfile()
            if coordinator.openFullScreenOnLaunch && !didAutoOpenFullScreen {
                didAutoOpenFullScreen = true
                playerEntry = .automatic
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
        .fullScreenCover(item: $playerEntry) { entry in
            if #available(iOS 18.0, *), entry.fromRadio, !reducePlayerMotion {
                FullScreenLyricsView(appScheme: colorScheme, entry: entry, usesSystemZoom: true)
                    .environment(coordinator)
                    .navigationTransition(.zoom(sourceID: "radioDisplay", in: playerZoom))
            } else {
                FullScreenLyricsView(appScheme: colorScheme, entry: entry)
                    .environment(coordinator)
            }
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
                .padding(.bottom, 14)
            }
            .background(LFDesign.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .alert("收音機播放控制", isPresented: Binding(
                get: { coordinator.radioNotice != nil && playerEntry == nil },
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

    private var homeVisible: Bool {
        dashboardPhase == .active && activeBottomTab == .home && playerEntry == nil
    }

    private var brandTitle: some View {
        let isPlaying = coordinator.snapshot?.isPlaying == true
        return VStack(alignment: .leading, spacing: 2) {
            Text("AurisMUSIC")
                .font(.system(size: 26, weight: .black, design: .default))
                .fontWidth(.expanded)
                .tracking(-1.2)
                .foregroundStyle(.primary)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 6) {
                SourceVinyl(source: coordinator.selectedSource, playing: isPlaying,
                            running: isPlaying && homeVisible && !reducePlayerMotion)
                Text(isPlaying ? "\(coordinator.selectedSource.rawValue) 同步中" : "\(coordinator.selectedSource.rawValue) 待命中")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(isPlaying ? LFDesign.accent : .secondary)
                    .contentTransition(.opacity)
                    .animation(LFDesign.chipSpring, value: isPlaying)
                if isPlaying && networkTelemetry.connectionKind != .offline {
                    SyncLamp(animate: homeVisible && !reducePlayerMotion)
                }
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.85)
    }

    private var networkBadge: some View {
        let scope = networkTelemetry.deviceSpeed == nil ? "App 資料" : "全機估算"
        let rate = networkTelemetry.deviceSpeed ?? networkTelemetry.speed
        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            showNetworkDetails = true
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
                    Text("·").foregroundStyle(.secondary)
                    Text(networkTelemetry.latencyLabel)
                        .font(.system(size: 11, weight: .bold).monospacedDigit())
                        .foregroundStyle(networkTelemetry.latencyColor)
                        .contentTransition(.numericText())
                        .animation(reducePlayerMotion ? nil : .easeOut(duration: 0.22), value: networkTelemetry.latencyMs)
                        .frame(width: 52, alignment: .trailing)
                }
                HStack(spacing: 3) {
                    Text(scope).font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
                    Image(systemName: "arrow.down").font(.system(size: 9, weight: .semibold))
                    Text(rate)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
            }
            .frame(width: 126, alignment: .trailing)
            .lineLimit(1)
            .minimumScaleFactor(0.82)
            .padding(.horizontal, 9)
            .padding(.vertical, 8)
            .lfLiquidGlass(in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(LFChipPressButtonStyle())
        .accessibilityLabel("\(networkTelemetry.connectionKind.rawValue)，歌詞服務延遲 \(networkTelemetry.latencyLabel)，\(scope)下載 \(rate)")
        .accessibilityHint("查看流量並測量歌詞服務延遲")
        .popover(isPresented: $showNetworkDetails) {
            VStack(alignment: .leading, spacing: 10) {
                Text("全機下載估算").font(.headline)
                Text(networkTelemetry.deviceSpeed ?? "暫無資料").font(.title2.bold().monospacedDigit())
                Text("包含 Apple Music、Spotify 串流及其他 App 在可讀取網路介面上的下載，無法單獨計算各 App。離線播放或已緩衝時，速率可能為零。")
                    .font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Divider()
                LabeledContent("App 資料", value: networkTelemetry.speed)
                LabeledContent("App 本次累計", value: networkTelemetry.formattedTraffic)
                Text("只計歌詞、翻譯與部分藝人資料。無法估算全機速率時，首頁改顯示這項數字。")
                    .font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                LabeledContent("歌詞服務延遲") {
                    Text(networkTelemetry.latencyLabel)
                        .monospacedDigit().foregroundStyle(networkTelemetry.latencyColor)
                }
                HStack {
                    if networkTelemetry.isMeasuring {
                        ProgressView().controlSize(.small)
                    } else if let ms = networkTelemetry.latestMs {
                        Text("最近一次 \(ms) ms").monospacedDigit()
                    } else {
                        Text(networkTelemetry.connectionKind == .offline ? "已離線" : "暫無資料")
                    }
                    Spacer()
                    Button("重新測量") { networkTelemetry.measureLatency() }
                        .disabled(networkTelemetry.isMeasuring || networkTelemetry.connectionKind == .offline)
                }
                .font(.footnote)
                Text("顯示最近最多 3 次 LRCLIB 網站回應時間的中位數，包含建立連線的時間。此數值不代表行動訊號強度。")
                    .font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: 234)
            .padding(18)
            .presentationCompactAdaptation(.popover)
        }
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

    private func openPlayer(_ entry: PlayerEntry) {
        guard playerEntry == nil else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        playerEntry = entry
    }

    private func radioDisplayWindow(isPlaying: Bool) -> some View {
        let screenBase = palette.display.color
        let display = VStack(alignment: .leading, spacing: 12) {
            Button {
                openPlayer(.artwork)
            } label: {
                TimelineView(.periodic(from: .now, by: 0.5)) { timeline in
                    radioTopRow(isPlaying: isPlaying, elapsed: computeElapsed(at: timeline.date))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("顯示專輯封面")
            .accessibilityValue(Text(coordinator.snapshot?.title ?? "等待播放音樂"))
            .accessibilityIdentifier("radio.artwork")

            radioLyricsPanel(isPlaying: isPlaying)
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
        return Group {
            if #available(iOS 18.0, *) {
                display.matchedTransitionSource(id: "radioDisplay", in: playerZoom)
            } else {
                display
            }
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
                    PlaybackDisc(running: isPlaying && homeVisible && !reducePlayerMotion)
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

    private func radioLyricsPanel(isPlaying: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("即時歌詞")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.84))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture { openPlayer(.captions) }
                    .accessibilityHidden(true)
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

            Button {
                openPlayer(.captions)
            } label: {
                VStack(spacing: 12) {
                    RadioCaption(visible: homeVisible)
                        .padding(12)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.black.opacity(0.24))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.07), lineWidth: 0.5)
                        )
                    TimelineView(.periodic(from: .now, by: 0.5)) { timeline in
                        let elapsed = computeElapsed(at: timeline.date)
                        radioProgressBar(progress: computeProgress(elapsed: elapsed), isPlaying: isPlaying)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .multilineTextAlignment(.leading)
            .accessibilityLabel("顯示即時歌詞")
            .accessibilityValue(Text(coordinator.currentLineText ?? "目前無歌詞"))
            .accessibilityIdentifier("radio.captions")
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
                artistProfileCard(info: artistService.currentInfo, snapshot: snap)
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

    private func artistProfileCard(info: ArtistProfileInfo?, snapshot: PlaybackSnapshot) -> some View {
        let source = coordinator.selectedSource
        let spotify = source == .spotify && snapshot.source == .spotify
            ? coordinator.spotify.primaryArtist(for: snapshot.trackID) : nil
        let displayName = spotify?.name ?? info?.artistName ?? snapshot.artist
        let page = ArtistPage(source: source, spotify: spotify, name: displayName,
                              apple: info?.appleMusicURL, wiki: info?.wikiURL)
        return VStack(alignment: .leading, spacing: 0) {
            ArtistVinyl(info: info, visible: homeVisible && !showSearchSheet)

            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(displayName)
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            if info?.appleMusicURL != nil {
                                Image(systemName: "checkmark.seal.fill")
                                    .font(.system(size: 15))
                                    .foregroundStyle(Color(red: 0.28, green: 0.78, blue: 0.56))
                            }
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

                    if let page {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            if let appURL = page.appURL {
                                openURL(appURL) { opened in
                                    if !opened { openURL(page.webURL) }
                                }
                            } else {
                                openURL(page.webURL)
                            }
                        } label: {
                            Text(page.title)
                                .font(.system(size: 12, weight: .semibold))
                                .padding(.horizontal, 4)
                                .padding(.vertical, 2)
                        }
                        .lfOfficialGlassButton(controlSize: .small)
                        .accessibilityLabel(Text(source == .spotify ? "Spotify " + displayName + "，" + page.title : page.title))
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
                    playerEntry = .automatic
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

private struct SyncLamp: View {
    let animate: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 15, paused: !animate)) { tick in
            let phase = tick.date.timeIntervalSinceReferenceDate * Double.pi
            let pulse = animate ? 0.5 + 0.5 * sin(phase) : 0.6
            Circle()
                .fill(Color.orange)
                .frame(width: 7, height: 7)
                .overlay(Circle().strokeBorder(Color.brown.opacity(0.28), lineWidth: 0.5))
                .shadow(color: .orange.opacity(0.28 + pulse * 0.52), radius: 2 + CGFloat(pulse) * 2)
                .opacity(0.72 + pulse * 0.28)
        }
        .frame(width: 9, height: 12)
        .accessibilityHidden(true)
    }
}

/// The record moves independently from the stationary source ring and status lamp.
private struct SourceVinyl: View {
    let source: MusicSource
    let playing: Bool
    let running: Bool
    @Environment(\.colorScheme) private var scheme

    private var tint: Color {
        switch source {
        case .appleMusic: return Color(red: 1, green: 0.25, blue: 0.32)
        case .spotify: return Color(red: 0.06, green: 0.79, blue: 0.48)
        case .shazam: return Color(red: 0.15, green: 0.48, blue: 1)
        }
    }

    var body: some View {
        ZStack {
            Circle().fill(Color(white: 0.06))
            DiscSpin(running: running, period: 8) {
                ZStack {
                    Circle().fill(AngularGradient(
                        colors: [.black, Color(white: 0.15), Color(white: 0.54),
                                 Color(white: 0.11), .black, Color(white: 0.09),
                                 Color(white: 0.33), Color(white: 0.08), .black],
                        center: .center, startAngle: .degrees(-135), endAngle: .degrees(225)))
                    Circle().stroke(.white.opacity(0.24), lineWidth: 0.5).frame(width: 13, height: 13)
                    Circle().stroke(.white.opacity(0.18), lineWidth: 0.5).frame(width: 10, height: 10)
                    Circle().fill(tint).frame(width: 7, height: 7)
                    Circle().fill(.white).frame(width: 2.2, height: 2.2)
                    Circle().fill(.white.opacity(0.92)).frame(width: 1.6, height: 1.6).offset(y: -6.4)
                }
                .frame(width: 16, height: 16)
            }
            Circle().strokeBorder(tint, lineWidth: 1.6)
                .shadow(color: tint.opacity(playing ? (scheme == .dark ? 0.62 : 0.36) : 0), radius: 2.5)
        }
        .frame(width: 20, height: 20)
        .saturation(playing ? 1 : 0.52)
        .opacity(playing ? 1 : 0.8)
        .accessibilityHidden(true)
    }
}

private struct PlaybackDisc: View {
    let running: Bool

    var body: some View {
        DiscSpin(running: running, period: 4) {
            Image(systemName: "opticaldisc.fill")
        }
        .frame(width: 15, height: 15)
        .accessibilityHidden(true)
    }
}

private struct DiscSpin<Face: View>: View {
    let running: Bool
    let period: Double
    @ViewBuilder let face: Face
    @State private var rotation = DiscRotation()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !running)) { _ in
            face.rotationEffect(.degrees(rotation.degrees(at: ProcessInfo.processInfo.systemUptime)))
                .transaction { $0.animation = nil }
        }
        .onChange(of: running, initial: true) { _, value in
            rotation.setRunning(value, at: ProcessInfo.processInfo.systemUptime, period: period)
        }
    }
}

/// Observe cue changes independently of the elapsed-time and progress timers.
private struct RadioCaption: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let visible: Bool

    var body: some View {
        let cue = coordinator.activeLineIndex
        let animate = visible && !reduceMotion && coordinator.snapshot?.isPlaying == true && cue != nil
        let placeholder = coordinator.isMarkedInstrumental ? "純音樂模式" : "開始播放後會顯示同步歌詞"
        ZStack(alignment: .leading) {
            VStack(alignment: .leading, spacing: 4) {
                Text(coordinator.currentLineText ?? placeholder)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.97))
                    .lineSpacing(2)
                    .lineLimit(2)
                    .minimumScaleFactor(0.82)
                    .layoutPriority(1)
                if let translation = coordinator.currentTranslatedText, !translation.isEmpty {
                    Text(translation)
                        .font(.system(size: 13))
                        .foregroundStyle(Color.white.opacity(0.84))
                        .lineLimit(2)
                        .minimumScaleFactor(0.84)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .id(cue)
            .transition(animate ? .push(from: .bottom) : .identity)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 80, alignment: .leading)
        .clipped()
        .animation(animate ? .easeOut(duration: 0.16) : nil, value: cue)
        .accessibilityElement(children: .combine)
    }
}

import SwiftData
import SwiftUI

// MARK: - Design Tokens (Editorial Minimalism + Lumen Micro-Glass + Hallmark/Emil)
enum LFDesign {
    static let canvas = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.06, green: 0.06, blue: 0.07, alpha: 1)
            : UIColor(red: 0.965, green: 0.965, blue: 0.968, alpha: 1)
    })

    static let surface = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.11, green: 0.11, blue: 0.12, alpha: 1)
            : UIColor.white
    })

    static let hairline = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor.white.withAlphaComponent(0.08)
            : UIColor.black.withAlphaComponent(0.065)
    })

    static let subtleFill = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor.white.withAlphaComponent(0.06)
            : UIColor.black.withAlphaComponent(0.04)
    })

    static let accent = adaptive(light: 0xAA481C, dark: 0xFF9867)
    static let connected = adaptive(light: 0x12713F, dark: 0x53DC88)
    static let destructive = adaptive(light: 0xC3222F, dark: 0xFF7B80)
    static let inverseLabel = adaptive(light: 0xFFFFFF, dark: 0x101012)

    private static func adaptive(light: Int, dark: Int) -> Color {
        Color(UIColor { traits in
            let rgb = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((rgb >> 16) & 255) / 255,
                           green: CGFloat((rgb >> 8) & 255) / 255,
                           blue: CGFloat(rgb & 255) / 255, alpha: 1)
        })
    }

    /// Active tint for the floating bottom Liquid Glass navigation pill
    static let tabActiveTint = adaptive(light: 0x075CC5, dark: 0x69B8FF)

    /// Neutral slate ink used for layered semi-transparent micro-glass shadows
    static let shadowPrimary = Color(red: 0.133, green: 0.149, blue: 0.188)
    static let shadowSecondary = Color(red: 0.125, green: 0.137, blue: 0.192)

    /// Lumen unified easing curve: cubic-bezier(0.22, 0.8, 0.2, 1)
    static let lumenEase = Animation.timingCurve(0.22, 0.8, 0.2, 1.0, duration: 0.34)

    /// Emil Kowalski responsive control curve: cubic-bezier(0.23, 1, 0.32, 1)
    static let emilEaseOut = Animation.timingCurve(0.23, 1.0, 0.32, 1.0, duration: 0.16)

    static let outerPadding: CGFloat = 18
    static let cardPadding: CGFloat = 18
    static let cardRadius: CGFloat = 20
    static let sectionSpacing: CGFloat = 14
}

/// Emil Kowalski tactile button feedback: scale(0.97) on press with 160ms ease-out.
/// Automatically skips scaling when iOS Reduce Motion is enabled.
private struct LFPressScaleButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var pressedScale: CGFloat = 0.97

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(!reduceMotion && configuration.isPressed ? pressedScale : 1.0)
            .opacity(configuration.isPressed ? 0.92 : 1.0)
            .animation(
                reduceMotion ? .easeOut(duration: 0.1) : LFDesign.emilEaseOut,
                value: configuration.isPressed
            )
    }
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
                                .init(color: isDark ? .white.opacity(0.14) : .white.opacity(0.95), location: 0.0),
                                .init(color: LFDesign.hairline, location: 0.35),
                                .init(color: LFDesign.hairline, location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.8
                    )
            )
            .shadow(
                color: LFDesign.shadowPrimary.opacity(isDark ? 0.28 : 0.048),
                radius: 11,
                x: 0,
                y: 9
            )
            .shadow(
                color: LFDesign.shadowSecondary.opacity(isDark ? 0.20 : 0.042),
                radius: 2.5,
                x: 0,
                y: 2
            )
    }
}

private extension View {
    func lfCard() -> some View { modifier(LFCardModifier()) }
}

private enum DashboardBottomTab: Int, CaseIterable, Identifiable {
    case home
    case share
    case settings

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .home: return "主頁"
        case .share: return "分享"
        case .settings: return "設定"
        }
    }

    var icon: String {
        switch self {
        case .home: return "house"
        case .share: return "square.and.arrow.up"
        case .settings: return "gearshape"
        }
    }
}

/// Subtle dotted bar sparkline inspired by editorial minimalist UI design.
private struct DottedPlaybackBar: View {
    let progress: Double
    let isPlaying: Bool
    private let columns = 28
    private let pattern = [2, 3, 2, 4, 3, 2, 5, 4, 3, 2, 4, 5, 3, 2, 4, 3, 2, 3, 5, 4, 2, 3, 4, 3, 2, 3, 2, 2]

    var body: some View {
        let activeCount = Int(Double(columns) * min(1, max(0, progress)))
        HStack(alignment: .bottom, spacing: 3.5) {
            ForEach(0..<columns, id: \.self) { col in
                let heightDots = pattern[col % pattern.count]
                let isLit = col <= activeCount && isPlaying
                VStack(spacing: 2.5) {
                    ForEach(0..<heightDots, id: \.self) { _ in
                        Circle()
                            .fill(isLit ? LFDesign.accent : LFDesign.subtleFill)
                            .frame(width: 3.5, height: 3.5)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
    }
}

struct MainDashboardView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @AppStorage(AppAppearance.storageKey) private var appearance: AppAppearance = .system
    @Namespace private var bottomTabNamespace
    @State private var activeBottomTab: DashboardBottomTab = .home

    @State private var showFullScreen = false
    @State private var didAutoOpenFullScreen = false
    @State private var showSearchSheet = false
    @State private var showSettings = false
    @State private var showShareCard = false
    @State private var networkTelemetry = NetworkTelemetryMonitor.shared
    @State private var isDraggingTabBar = false
    @State private var tabDragPositionX: CGFloat? = nil
    @State private var hoveredDragTab: DashboardBottomTab? = nil

    private var pillAnimation: Animation? {
        reduceMotion ? .easeOut(duration: 0.14) : LFDesign.lumenEase
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: LFDesign.sectionSpacing) {
                    headerRow
                    nowPlayingCard
                    displayModesCard
                }
                .padding(.horizontal, LFDesign.outerPadding)
                .padding(.top, 8)
                .padding(.bottom, 108)
            }
            .background(LFDesign.canvas.ignoresSafeArea())
            .safeAreaInset(edge: .bottom, spacing: 0) {
                floatingLiquidGlassBottomBar
                    .padding(.horizontal, 26)
                    .padding(.bottom, 10)
            }
            .toolbar(.hidden, for: .navigationBar)
            .onAppear {
                coordinator.attachModelContext(modelContext)
                coordinator.startMonitoring()
                networkTelemetry.start()
                if coordinator.openFullScreenOnLaunch && !didAutoOpenFullScreen {
                    didAutoOpenFullScreen = true
                    showFullScreen = true
                }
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
            .sheet(isPresented: $showSettings) {
                SettingsAndPaywallView(appearance: $appearance)
                    .environment(coordinator)
            }
            .sheet(isPresented: $showShareCard) {
                LyricCardShareView()
                    .environment(coordinator)
                    .preferredColorScheme(appearance.colorScheme)
            }
            .onChange(of: showShareCard) { _, isPresented in
                if !isPresented {
                    withAnimation(pillAnimation) {
                        activeBottomTab = .home
                    }
                }
            }
            .onChange(of: showSettings) { _, isPresented in
                if !isPresented {
                    withAnimation(pillAnimation) {
                        activeBottomTab = .home
                    }
                }
            }
        }
        .preferredColorScheme(appearance.colorScheme)
    }

    private static func formatTime(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    // MARK: - Editorial Header (Hallmark: no decorative dot, no middle-dot meta string)
    private var headerRow: some View {
        let isPlaying = coordinator.snapshot?.isPlaying == true
        return HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 3) {
                Text("AurisMUSIC")
                    .font(.system(size: 26, weight: .semibold, design: .default))
                    .foregroundStyle(.primary)
                HStack(spacing: 6) {
                    ServiceBrandIcon(source: coordinator.selectedSource, size: 18)
                    Text(isPlaying ? "\(coordinator.selectedSource.rawValue) 同步中" : "\(coordinator.selectedSource.rawValue) 待命中")
                        .font(.system(size: 12.5, weight: .regular))
                        .foregroundStyle(isPlaying ? LFDesign.accent : .secondary)
                }
            }
            Spacer()

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                networkTelemetry.measureLatency()
            } label: {
                VStack(alignment: .trailing, spacing: 2) {
                    HStack(spacing: 4) {
                        Image(systemName: networkTelemetry.connectionKind.iconName)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(networkTelemetry.connectionKind == .offline ? LFDesign.destructive : .primary.opacity(0.78))
                        Text(networkTelemetry.connectionKind.rawValue)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.primary.opacity(0.86))
                        if let ms = networkTelemetry.latencyMs {
                            Text("·")
                                .foregroundStyle(.secondary)
                            Text("\(ms) ms")
                                .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                                .foregroundStyle(networkTelemetry.latencyColor)
                        } else if networkTelemetry.connectionKind != .offline {
                            Text("…")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                    Text("歌詞流量 \(networkTelemetry.formattedTraffic)")
                        .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(LFDesign.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(LFDesign.hairline, lineWidth: 0.75)
                )
            }
            .buttonStyle(LFPressScaleButtonStyle())
            .accessibilityLabel("網路連線狀態與延遲，點擊重新測速")
        }
        .padding(.bottom, 4)
    }

    // MARK: - Now Playing Card
    private var nowPlayingCard: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { timeline in
            let realElapsed: TimeInterval = {
                guard let snap = coordinator.snapshot else { return 0 }
                return min(max(0, snap.duration), max(0, snap.currentPosition(at: timeline.date, offsetMs: 0)))
            }()
            let progress: Double = {
                guard let snap = coordinator.snapshot, snap.duration > 0 else { return 0 }
                return min(1, max(0, realElapsed / snap.duration))
            }()

            VStack(alignment: .leading, spacing: 14) {
                // Tappable top + lyrics block: album cover, marquee title/artist, fixed-height lyrics, dotted bar
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .center, spacing: 12) {
                        Group {
                            if let art = coordinator.artworkImage {
                                Image(uiImage: art)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                            } else {
                                ZStack {
                                    LFDesign.subtleFill
                                    Image(systemName: "music.note")
                                        .font(.system(size: 20, weight: .medium))
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .frame(width: 52, height: 52)
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(LFDesign.hairline, lineWidth: 0.7)
                        )

                        VStack(alignment: .leading, spacing: 2) {
                            AppleMusicMarqueeText(
                                text: coordinator.snapshot?.title ?? "等待播放音樂",
                                font: .system(size: 16, weight: .semibold),
                                color: Color.primary
                            )
                            .frame(height: 21)

                            AppleMusicMarqueeText(
                                text: coordinator.snapshot?.artist ?? coordinator.statusMessage,
                                font: .system(size: 13, weight: .regular),
                                color: Color.secondary
                            )
                            .frame(height: 18)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        if let snap = coordinator.snapshot, snap.duration > 0 {
                            Text("\(Self.formatTime(realElapsed)) / \(Self.formatTime(snap.duration))")
                                .font(.system(size: 11, weight: .medium).monospacedDigit())
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(LFDesign.subtleFill, in: Capsule())
                        }
                    }

                    // Fixed-height lyric readout so card height stays rock-steady across short/long lines
                    VStack(alignment: .leading, spacing: 5) {
                        Text(coordinator.currentLineText ?? (coordinator.isMarkedInstrumental ? "純音樂模式" : "開始播放後會顯示同步歌詞"))
                            .font(.system(size: 21, weight: .medium))
                            .foregroundStyle(.primary)
                            .lineSpacing(3)
                            .lineLimit(2)
                            .minimumScaleFactor(0.86)

                        if let translated = coordinator.currentTranslatedText, !translated.isEmpty {
                            Text(translated)
                                .font(.system(size: 14, weight: .regular))
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                                .minimumScaleFactor(0.88)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 88, maxHeight: 88, alignment: .topLeading)

                    DottedPlaybackBar(progress: progress, isPlaying: coordinator.snapshot?.isPlaying == true)
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    showFullScreen = true
                }
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel("開啟全螢幕提詞機")

                if coordinator.selectedSource == .spotify && !coordinator.spotify.isConnected {
                    Divider().overlay(LFDesign.hairline)
                    HStack(spacing: 10) {
                        Text("需先連結 Spotify 帳號才能同步播放")
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer()
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            showSettings = true
                        } label: {
                            Text("前往設定")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(LFDesign.inverseLabel)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(LFDesign.accent, in: Capsule())
                        }
                        .buttonStyle(LFPressScaleButtonStyle())
                    }
                } else if coordinator.selectedSource == .appleMusic || coordinator.selectedSource == .spotify {
                    Divider().overlay(LFDesign.hairline)
                    HStack(spacing: 0) {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            coordinator.toggleShuffle()
                        } label: {
                            Image(systemName: "shuffle")
                                .font(.system(size: 15, weight: coordinator.isShuffleEnabled ? .semibold : .regular))
                                .foregroundStyle(coordinator.isShuffleEnabled ? LFDesign.accent : .secondary)
                                .frame(width: 36, height: 36)
                                .contentShape(Circle())
                        }
                        .buttonStyle(LFPressScaleButtonStyle(pressedScale: 0.90))
                        .accessibilityLabel(coordinator.isShuffleEnabled ? "隨機播放中" : "序列播放中")

                        Spacer(minLength: 4)

                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            coordinator.previousTrack()
                        } label: {
                            Image(systemName: "backward.fill")
                                .font(.system(size: 15))
                                .frame(width: 36, height: 36)
                                .contentShape(Circle())
                        }
                        .buttonStyle(LFPressScaleButtonStyle(pressedScale: 0.92))

                        Spacer(minLength: 4)

                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            coordinator.togglePlayPause()
                        } label: {
                            Image(systemName: coordinator.snapshot?.isPlaying == true ? "pause.fill" : "play.fill")
                                .font(.system(size: 18))
                                .frame(width: 44, height: 44)
                                .contentShape(Circle())
                                .lfLiquidGlass(in: Circle())
                        }
                        .buttonStyle(LFPressScaleButtonStyle(pressedScale: 0.94))

                        Spacer(minLength: 4)

                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            coordinator.nextTrack()
                        } label: {
                            Image(systemName: "forward.fill")
                                .font(.system(size: 15))
                                .frame(width: 36, height: 36)
                                .contentShape(Circle())
                        }
                        .buttonStyle(LFPressScaleButtonStyle(pressedScale: 0.92))

                        Spacer(minLength: 4)

                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            coordinator.cycleRepeatMode()
                        } label: {
                            Image(systemName: coordinator.repeatMode == .one ? "repeat.1" : "repeat")
                                .font(.system(size: 15, weight: coordinator.repeatMode != .off ? .semibold : .regular))
                                .foregroundStyle(coordinator.repeatMode != .off ? LFDesign.accent : .secondary)
                                .frame(width: 36, height: 36)
                                .contentShape(Circle())
                        }
                        .buttonStyle(LFPressScaleButtonStyle(pressedScale: 0.90))
                        .accessibilityLabel(coordinator.repeatMode == .one ? "單曲循環" : (coordinator.repeatMode == .all ? "列表循環" : "關閉循環"))
                    }
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 4)
                }
            }
        }
        .lfCard()
    }

    // MARK: - Display Mode Rows
    private var displayModesCard: some View {
        @Bindable var coord = coordinator
        return VStack(spacing: 0) {
            rowHeader(title: "顯示位置")

            HStack {
                Label("桌面小工具", systemImage: "square.grid.2x2")
                    .font(.system(size: 14, weight: .regular))
                Spacer()
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    coordinator.refreshHomeWidget()
                } label: {
                    Text("立即更新")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .lfLiquidGlass(in: Capsule())
                }
                .buttonStyle(LFPressScaleButtonStyle())
            }
            .padding(.vertical, 9)

            Divider().overlay(LFDesign.hairline)

            Toggle(isOn: $coord.showTranslation) {
                Label("自動繁中翻譯", systemImage: "character.book.closed")
                    .font(.system(size: 14, weight: .regular))
            }
            .tint(LFDesign.accent)
            .padding(.vertical, 11)
        }
        .lfCard()
    }

    // MARK: - Draggable Floating Apple Liquid Glass Capsule Bar
    private var floatingLiquidGlassBottomBar: some View {
        let isDark = colorScheme == .dark
        let tabs = DashboardBottomTab.allCases
        let count = CGFloat(tabs.count)
        let activeIndex = CGFloat(activeBottomTab.rawValue)

        return GeometryReader { geo in
            let insetH: CGFloat = 6
            let insetV: CGFloat = 5
            let innerWidth = max(1, geo.size.width - insetH * 2)
            let tabWidth = innerWidth / count
            let pillWidth = tabWidth
            let pillHeight = max(1, geo.size.height - insetV * 2)

            let rawCenterX = tabDragPositionX ?? (insetH + tabWidth * (activeIndex + 0.5))
            let minCenter = insetH + tabWidth * 0.5
            let maxCenter = insetH + innerWidth - tabWidth * 0.5
            let clampedCenterX: CGFloat = {
                if rawCenterX < minCenter {
                    let over = minCenter - rawCenterX
                    return minCenter - over * 0.18
                } else if rawCenterX > maxCenter {
                    let over = rawCenterX - maxCenter
                    return maxCenter + over * 0.18
                }
                return rawCenterX
            }()

            ZStack(alignment: .leading) {
                // Continuous draggable Liquid Glass sliding lens pill
                Capsule()
                    .fill(
                        isDark
                            ? Color.white.opacity(isDraggingTabBar ? 0.20 : 0.14)
                            : Color.white.opacity(isDraggingTabBar ? 0.98 : 0.92)
                    )
                    .overlay(
                        Capsule()
                            .strokeBorder(
                                LinearGradient(
                                    stops: [
                                        .init(color: isDark ? .white.opacity(isDraggingTabBar ? 0.52 : 0.32) : .white, location: 0.0),
                                        .init(color: isDark ? .white.opacity(0.08) : .black.opacity(0.05), location: 1.0)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: isDraggingTabBar ? 1.1 : 0.8
                            )
                    )
                    .shadow(
                        color: LFDesign.shadowPrimary.opacity(isDark ? (isDraggingTabBar ? 0.42 : 0.30) : (isDraggingTabBar ? 0.14 : 0.08)),
                        radius: isDraggingTabBar ? 10 : 6,
                        x: 0,
                        y: isDraggingTabBar ? 5 : 3
                    )
                    .frame(width: pillWidth, height: pillHeight)
                    .scaleEffect(
                        x: (!reduceMotion && isDraggingTabBar) ? 1.08 : 1.0,
                        y: (!reduceMotion && isDraggingTabBar) ? 1.06 : 1.0
                    )
                    .position(x: clampedCenterX, y: geo.size.height / 2)
                    .animation(
                        reduceMotion
                            ? .easeOut(duration: 0.12)
                            : (isDraggingTabBar ? .interactiveSpring(response: 0.16, dampingFraction: 0.82) : .spring(response: 0.34, dampingFraction: 0.72)),
                        value: clampedCenterX
                    )
                    .animation(
                        reduceMotion ? .easeOut(duration: 0.1) : .spring(response: 0.24, dampingFraction: 0.68),
                        value: isDraggingTabBar
                    )

                // Tab icons & labels (highlighted live as the glass pill glides beneath them)
                HStack(spacing: 0) {
                    ForEach(tabs) { tab in
                        let isHighlighted = (hoveredDragTab ?? activeBottomTab) == tab
                        VStack(spacing: 3) {
                            Image(systemName: tab.icon)
                                .font(.system(size: 18, weight: isHighlighted ? .semibold : .medium))
                                .scaleEffect(!reduceMotion && isHighlighted && isDraggingTabBar ? 1.08 : 1.0)
                                .animation(.spring(response: 0.22, dampingFraction: 0.68), value: isHighlighted)
                            Text(tab.title)
                                .font(.system(size: 10.5, weight: isHighlighted ? .semibold : .medium))
                        }
                        .foregroundStyle(isHighlighted ? LFDesign.tabActiveTint : .primary)
                        .frame(width: tabWidth, height: geo.size.height)
                    }
                }
                .padding(.horizontal, insetH)
            }
            .contentShape(Capsule())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .local)
                    .onChanged { value in
                        let x = value.location.x
                        let clampedIndex = min(tabs.count - 1, max(0, Int(((x - insetH) / tabWidth).rounded(.down))))
                        let targetTab = tabs[clampedIndex]
                        if !isDraggingTabBar {
                            isDraggingTabBar = true
                        }
                        tabDragPositionX = x
                        if hoveredDragTab != targetTab {
                            if hoveredDragTab != nil {
                                UISelectionFeedbackGenerator().selectionChanged()
                            }
                            hoveredDragTab = targetTab
                        }
                    }
                    .onEnded { value in
                        let x = value.location.x
                        let clampedIndex = min(tabs.count - 1, max(0, Int(((x - insetH) / tabWidth).rounded(.down))))
                        let finalTab = tabs[clampedIndex]
                        UISelectionFeedbackGenerator().selectionChanged()
                        withAnimation(reduceMotion ? .easeOut(duration: 0.12) : .spring(response: 0.34, dampingFraction: 0.72)) {
                            activeBottomTab = finalTab
                            tabDragPositionX = nil
                            hoveredDragTab = nil
                            isDraggingTabBar = false
                        }
                        let delay: TimeInterval = (finalTab == .home || reduceMotion) ? 0.0 : 0.14
                        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                            switch finalTab {
                            case .home:
                                break
                            case .share:
                                showShareCard = true
                            case .settings:
                                showSettings = true
                            }
                        }
                    }
            )
        }
        .frame(height: 62)
        .lfLiquidGlass(in: Capsule())
        .overlay(
            Capsule()
                .strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: isDark ? .white.opacity(0.24) : .white.opacity(0.95), location: 0.0),
                            .init(color: isDark ? .white.opacity(0.06) : .black.opacity(0.05), location: 0.55),
                            .init(color: isDark ? .white.opacity(0.14) : .white.opacity(0.55), location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.75
                )
                .allowsHitTesting(false)
        )
        .shadow(
            color: LFDesign.shadowPrimary.opacity(isDark ? 0.36 : 0.085),
            radius: 12,
            x: 0,
            y: 9
        )
        .shadow(
            color: LFDesign.shadowSecondary.opacity(isDark ? 0.24 : 0.058),
            radius: 3,
            x: 0,
            y: 2
        )
    }

    private func rowHeader(title: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.bottom, 6)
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

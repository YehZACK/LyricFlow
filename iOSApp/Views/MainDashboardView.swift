import SwiftData
import SwiftUI

// MARK: - Design Tokens (Editorial Minimalism + Retro Radio Hardware + Official iOS 26 Liquid Glass)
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

    /// Active tint for the native iOS 26 Liquid Glass TabView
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

/// Tactile physical brushed-aluminum radio key button style (Braun / Dieter Rams hardware feel).
private struct RadioHardwareKeyStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                    .fill(
                        LinearGradient(
                            stops: [
                                .init(color: Color(white: configuration.isPressed ? 0.78 : 0.91), location: 0.0),
                                .init(color: Color(white: configuration.isPressed ? 0.72 : 0.83), location: 0.55),
                                .init(color: Color(white: configuration.isPressed ? 0.64 : 0.73), location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [.white.opacity(configuration.isPressed ? 0.25 : 0.72), .black.opacity(0.32)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.6
                    )
            )
            .shadow(
                color: .black.opacity(configuration.isPressed ? 0.18 : 0.42),
                radius: configuration.isPressed ? 1.0 : 2.5,
                x: 0,
                y: configuration.isPressed ? 0.5 : 2.0
            )
            .scaleEffect(!reduceMotion && configuration.isPressed ? 0.97 : 1.0)
            .offset(y: !reduceMotion && configuration.isPressed ? 1.2 : 0)
            .animation(reduceMotion ? .easeOut(duration: 0.08) : .spring(response: 0.18, dampingFraction: 0.76), value: configuration.isPressed)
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
                                .init(color: isDark ? .white.opacity(0.06) : .white.opacity(0.85), location: 0.0),
                                .init(color: LFDesign.hairline.opacity(0.6), location: 0.35),
                                .init(color: LFDesign.hairline.opacity(0.5), location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.5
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

struct MainDashboardView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.openURL) private var openURL

    @AppStorage(AppAppearance.storageKey) private var appearance: AppAppearance = .system
    @State private var activeBottomTab: DashboardBottomTab = .home

    @State private var showFullScreen = false
    @State private var didAutoOpenFullScreen = false
    @State private var showSearchSheet = false
    @State private var isBioExpanded = false
    @State private var networkTelemetry = NetworkTelemetryMonitor.shared
    @State private var artistService = ArtistInfoService.shared

    var body: some View {
        // Official iOS 26 Native Liquid Glass TabView:
        // Automatically renders Apple's authentic floating glass capsule bar, optical refracting
        // sliding droplet lens, drag-to-scrub gesture, haptics, and light/dark adaptation.
        TabView(selection: $activeBottomTab) {
            homeTabContent
                .tabItem {
                    Label(DashboardBottomTab.home.title, systemImage: DashboardBottomTab.home.icon)
                }
                .tag(DashboardBottomTab.home)

            LyricCardShareView(embeddedInTab: true)
                .environment(coordinator)
                .tabItem {
                    Label(DashboardBottomTab.share.title, systemImage: DashboardBottomTab.share.icon)
                }
                .tag(DashboardBottomTab.share)

            SettingsAndPaywallView(appearance: $appearance, embeddedInTab: true)
                .environment(coordinator)
                .tabItem {
                    Label(DashboardBottomTab.settings.title, systemImage: DashboardBottomTab.settings.icon)
                }
                .tag(DashboardBottomTab.settings)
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
                    retroRadioPlayerCard
                    artistDiscoverySection
                }
                .padding(.horizontal, LFDesign.outerPadding)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .background(LFDesign.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private static func formatTime(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    // MARK: - Editorial Header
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
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .lfLiquidGlass(in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("網路連線狀態與延遲，點擊重新測速")
        }
        .padding(.bottom, 4)
    }

    // MARK: - Retro Radio Hardware Card (Album + Live Lyrics Display + Physical Speaker Grille & 4 Silver Keys)
    private var retroRadioPlayerCard: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { timeline in
            let isPlaying = coordinator.snapshot?.isPlaying == true
            let realElapsed: TimeInterval = {
                guard let snap = coordinator.snapshot else { return 0 }
                return min(max(0, snap.duration), max(0, snap.currentPosition(at: timeline.date, offsetMs: 0)))
            }()
            let progress: Double = {
                guard let snap = coordinator.snapshot, snap.duration > 0 else { return 0 }
                return min(1, max(0, realElapsed / snap.duration))
            }()

            let chassisBase = Color(red: 0.145, green: 0.086, blue: 0.102)
            let screenBase = Color(red: 0.188, green: 0.118, blue: 0.137)
            let artworkTint = coordinator.artworkPalette.accent

            VStack(spacing: 14) {
                // Recessed Top Display Window (Tap anywhere to open Full-Screen Lyrics)
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .top, spacing: 14) {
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
                                        .foregroundStyle(.white.opacity(0.45))
                                }
                            }
                        }
                        .frame(width: 88, height: 88)
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.6)
                        )
                        .shadow(color: .black.opacity(0.32), radius: 6, y: 3)

                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Image(systemName: "opticaldisc.fill")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(isPlaying ? Color.white.opacity(0.92) : Color.white.opacity(0.55))
                                Text(isPlaying ? "正在播放" : (coordinator.snapshot != nil ? "已暫停" : "等待播放"))
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(Color.white.opacity(0.86))
                                Spacer(minLength: 4)
                                if let snap = coordinator.snapshot, snap.duration > 0 {
                                    Text("\(Self.formatTime(realElapsed)) / \(Self.formatTime(snap.duration))")
                                        .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                                        .foregroundStyle(Color.white.opacity(0.52))
                                }
                            }

                            VStack(alignment: .leading, spacing: 3) {
                                AppleMusicMarqueeText(
                                    text: coordinator.snapshot?.title ?? "等待播放音樂",
                                    font: .system(size: 17, weight: .semibold),
                                    color: Color.white
                                )
                                .frame(height: 22)

                                AppleMusicMarqueeText(
                                    text: coordinator.snapshot?.artist ?? coordinator.statusMessage,
                                    font: .system(size: 14, weight: .regular),
                                    color: Color.white.opacity(0.62)
                                )
                                .frame(height: 19)
                            }
                            .padding(.top, 2)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    // Middle Section: Live Synced Lyrics (replaces "最近播放" area)
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(spacing: 6) {
                            Text("即時歌詞")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.54))
                            Spacer()
                            if coordinator.selectedSource == .spotify && !coordinator.spotify.isConnected {
                                Button {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    activeBottomTab = .settings
                                } label: {
                                    Text("連結 Spotify")
                                        .font(.system(size: 11, weight: .semibold))
                                }
                                .lfOfficialGlassProminentButton(tint: LFDesign.accent, controlSize: .mini)
                            }
                        }

                        VStack(alignment: .leading, spacing: 5) {
                            Text(coordinator.currentLineText ?? (coordinator.isMarkedInstrumental ? "純音樂模式" : "開始播放後會顯示同步歌詞"))
                                .font(.system(size: 19, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(0.95))
                                .lineSpacing(3)
                                .lineLimit(2)
                                .minimumScaleFactor(0.84)

                            if let translated = coordinator.currentTranslatedText, !translated.isEmpty {
                                Text(translated)
                                    .font(.system(size: 13.5, weight: .regular))
                                    .foregroundStyle(Color.white.opacity(0.62))
                                    .lineLimit(2)
                                    .minimumScaleFactor(0.88)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 74, maxHeight: 74, alignment: .topLeading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.black.opacity(0.24))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.07), lineWidth: 0.5)
                        )

                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(Color.white.opacity(0.12))
                                    .frame(height: 3)
                                Capsule()
                                    .fill(Color.white.opacity(isPlaying ? 0.78 : 0.35))
                                    .frame(width: max(0, geo.size.width * progress), height: 3)
                            }
                        }
                        .frame(height: 3)
                        .padding(.top, 2)
                    }
                }
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(screenBase)
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [artworkTint.opacity(0.14), Color.clear],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.07), lineWidth: 0.6)
                )
                .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .onTapGesture {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    showFullScreen = true
                }
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel("開啟全螢幕提詞機")

                Rectangle()
                    .fill(Color.white.opacity(0.06))
                    .frame(height: 0.8)
                    .padding(.horizontal, 2)

                // Lower Hardware Deck: Braun Speaker Grille (Left) + 4 Tactile Silver Keys (Right)
                HStack(alignment: .bottom, spacing: 12) {
                    VStack(spacing: 4) {
                        ForEach(0..<7, id: \.self) { _ in
                            Capsule()
                                .fill(Color.black.opacity(0.55))
                                .frame(height: 3.2)
                                .overlay(
                                    Capsule()
                                        .stroke(Color.white.opacity(0.06), lineWidth: 0.4)
                                )
                        }
                    }
                    .frame(width: 64)
                    .padding(.bottom, 1)
                    .accessibilityHidden(true)

                    HStack(spacing: 6) {
                        radioKeyButton(
                            label: "SHUFFLE",
                            ledActive: coordinator.isShuffleEnabled,
                            showLed: true,
                            accessibilityLabel: coordinator.isShuffleEnabled ? "關閉隨機播放" : "開啟隨機播放"
                        ) {
                            coordinator.toggleShuffle()
                        }

                        radioKeyButton(
                            label: "PLAY",
                            ledActive: isPlaying,
                            showLed: true,
                            accessibilityLabel: isPlaying ? "暫停播放" : "開始播放"
                        ) {
                            coordinator.togglePlayPause()
                        }

                        radioKeyButton(
                            label: "PREVIOUS",
                            ledActive: false,
                            showLed: false,
                            accessibilityLabel: "上一首"
                        ) {
                            coordinator.previousTrack()
                        }

                        radioKeyButton(
                            label: "NEXT",
                            ledActive: false,
                            showLed: false,
                            accessibilityLabel: "下一首"
                        ) {
                            coordinator.nextTrack()
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 2)
                .padding(.bottom, 2)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(chassisBase)
                    .overlay(
                        RoundedRectangle(cornerRadius: 26, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [artworkTint.opacity(0.18), Color.black.opacity(0.28)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.14), Color.white.opacity(0.03), Color.black.opacity(0.35)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1.0
                    )
            )
            .shadow(
                color: Color.black.opacity(colorScheme == .dark ? 0.45 : 0.20),
                radius: 16,
                x: 0,
                y: 10
            )
        }
    }

    private func radioKeyButton(
        label: String,
        ledActive: Bool,
        showLed: Bool,
        accessibilityLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 3.5) {
                if showLed {
                    Circle()
                        .fill(ledActive ? Color(red: 0.24, green: 0.88, blue: 0.46) : Color.white.opacity(0.22))
                        .frame(width: 5, height: 5)
                        .shadow(color: ledActive ? Color(red: 0.24, green: 0.88, blue: 0.46).opacity(0.75) : .clear, radius: 3)
                }
                Text(label)
                    .font(.system(size: 8.5, weight: .semibold, design: .rounded))
                    .tracking(0.3)
                    .foregroundStyle(Color.white.opacity(0.78))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(height: 11)

            Button {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                action()
            } label: {
                Color.clear
                    .frame(maxWidth: .infinity)
                    .frame(height: 30)
            }
            .buttonStyle(RadioHardwareKeyStyle())
            .accessibilityLabel(accessibilityLabel)
        }
        .frame(maxWidth: .infinity)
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
                    .font(.system(size: 13.5))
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
            // Top Hero Portrait Image with "藝人簡介" overlay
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
                .frame(height: 210)
                .clipped()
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
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.5), radius: 4, y: 1)
                    Spacer()
                    if artistService.isLoading {
                        ProgressView()
                            .tint(.white)
                            .scaleEffect(0.8)
                    }
                }
                .padding(14)
            }

            // Bottom Body: Name + Verified Badge + Action Button + Fans + Bio
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(displayName)
                                .font(.system(size: 19, weight: .bold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 15))
                                .foregroundStyle(Color(red: 0.28, green: 0.78, blue: 0.56))
                        }

                        let metaLine: String = {
                            var parts: [String] = []
                            if let fans = info?.formattedFans { parts.append(fans) }
                            if let genre = info?.genre { parts.append(genre) }
                            if parts.isEmpty, let albums = info?.albumCount, albums > 0 {
                                parts.append("\(albums) 張發行作品")
                            }
                            return parts.isEmpty ? "正在即時偵測藝人資料…" : parts.joined(separator: " · ")
                        }()
                        Text(metaLine)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 6)

                    if let targetURL = info?.appleMusicURL ?? info?.wikiURL {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            openURL(targetURL)
                        } label: {
                            Text(info?.appleMusicURL != nil ? "藝人頁" : "維基")
                                .font(.system(size: 12.5, weight: .semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                        }
                        .lfOfficialGlassButton(controlSize: .small)
                    }
                }

                if let bio = info?.bio, !bio.isEmpty {
                    Text(bio)
                        .font(.system(size: 13.5, weight: .regular))
                        .foregroundStyle(.secondary)
                        .lineSpacing(3.5)
                        .lineLimit(isBioExpanded ? nil : 3)
                        .onTapGesture {
                            withAnimation(.easeInOut(duration: 0.22)) {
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
        .shadow(
            color: LFDesign.shadowPrimary.opacity(colorScheme == .dark ? 0.28 : 0.048),
            radius: 11,
            x: 0,
            y: 9
        )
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

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("提供者")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.primary)
                Spacer()
                if let year = info?.releaseYear {
                    Text(year)
                        .font(.system(size: 12.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(primaryArtist)
                        .font(.system(size: 15.5, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text("主要藝人")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if let url = info?.appleMusicURL {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        openURL(url)
                    } label: {
                        Text("查看作品")
                            .font(.system(size: 12, weight: .semibold))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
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
                        .font(.system(size: 12.5))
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
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
            }

            if let copyright = info?.copyright, !copyright.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text(copyright)
                        .font(.system(size: 12.5, weight: .regular))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lfCard()
    }

    private func topReleasesCard(releases: [ArtistReleaseItem], artistName: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("\(artistName) 的熱門作品")
                    .font(.system(size: 15, weight: .bold))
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
                        .frame(width: 46, height: 46)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title)
                                .font(.system(size: 14.5, weight: .semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Text(item.subtitle)
                                .font(.system(size: 12.5))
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
                .buttonStyle(.plain)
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
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.primary)
                Spacer()
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    showFullScreen = true
                } label: {
                    Text("開啟播放器")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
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
                        .frame(width: 46, height: 46)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

                        VStack(alignment: .leading, spacing: 2) {
                            Text(nextTrack.title)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Text(nextTrack.artist)
                                .font(.system(size: 13))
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
                .buttonStyle(.plain)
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

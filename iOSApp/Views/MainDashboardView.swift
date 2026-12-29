import SwiftData
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Design Tokens (De-AI'd Editorial Minimalism)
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

    /// Single restrained warm accent (replaces loud neon/rainbow gradients)
    static let accent = Color(red: 0.86, green: 0.43, blue: 0.23)

    static let outerPadding: CGFloat = 18
    static let cardPadding: CGFloat = 18
    static let cardRadius: CGFloat = 18
    static let sectionSpacing: CGFloat = 14
}

private struct LFCardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(LFDesign.cardPadding)
            .background(
                RoundedRectangle(cornerRadius: LFDesign.cardRadius, style: .continuous)
                    .fill(LFDesign.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: LFDesign.cardRadius, style: .continuous)
                    .strokeBorder(LFDesign.hairline, lineWidth: 0.6)
            )
            .shadow(color: .black.opacity(0.025), radius: 8, x: 0, y: 2)
    }
}

private extension View {
    func lfCard() -> some View { modifier(LFCardModifier()) }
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

    @State private var showFullScreen = false
    @State private var showSearchSheet = false
    @State private var showSettings = false
    @State private var showShareCard = false
    @State private var showFileImporter = false

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: LFDesign.sectionSpacing) {
                    headerRow
                    nowPlayingCard
                    displayModesCard
                    delayCalibrationCard
                    quickActionsStrip
                }
                .padding(.horizontal, LFDesign.outerPadding)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .background(LFDesign.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .onAppear {
                coordinator.attachModelContext(modelContext)
                coordinator.startMonitoring()
            }
            .fullScreenCover(isPresented: $showFullScreen) {
                FullScreenLyricsView()
                    .environment(coordinator)
            }
            .sheet(isPresented: $showSearchSheet) {
                ManualLyricSearchSheet()
                    .environment(coordinator)
            }
            .sheet(isPresented: $showSettings) {
                SettingsAndPaywallView()
                    .environment(coordinator)
            }
            .sheet(isPresented: $showShareCard) {
                LyricCardShareView()
                    .environment(coordinator)
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.plainText, .xml],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result, let url = urls.first {
                    coordinator.importLocalLyricFile(url: url)
                }
            }
        }
    }

    // MARK: - Editorial Header
    private var headerRow: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("靈動歌詞")
                    .font(.system(size: 26, weight: .semibold, design: .default))
                    .foregroundStyle(.primary)
                HStack(spacing: 6) {
                    Circle()
                        .fill(coordinator.snapshot?.isPlaying == true ? LFDesign.accent : Color.secondary.opacity(0.4))
                        .frame(width: 6, height: 6)
                    Text(coordinator.snapshot?.isPlaying == true ? "\(coordinator.selectedSource.rawValue) 同步中" : "待機中 · \(coordinator.selectedSource.rawValue)")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button {
                showSettings = true
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.primary)
                    .frame(width: 36, height: 36)
                    .background(LFDesign.surface, in: Circle())
                    .overlay(Circle().strokeBorder(LFDesign.hairline, lineWidth: 0.6))
            }
            .buttonStyle(.plain)
        }
        .padding(.bottom, 4)
    }

    // MARK: - Now Playing Card
    private var nowPlayingCard: some View {
        let progress: Double = {
            guard let snap = coordinator.snapshot, snap.duration > 0 else { return 0 }
            let pos = snap.currentPosition(offsetMs: coordinator.trackOffsetMs + coordinator.currentRoute.offsetMilliseconds)
            return min(1, max(0, pos / snap.duration))
        }()

        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Text(coordinator.snapshot?.title ?? "等待播放音樂")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer()
                if let source = coordinator.lyrics?.sourceName {
                    Text(source)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(LFDesign.subtleFill, in: Capsule())
                }
            }

            // Primary lyric readout (calm, light-weight editorial hierarchy)
            VStack(alignment: .leading, spacing: 5) {
                Text(coordinator.currentLineText ?? (coordinator.isMarkedInstrumental ? "純音樂模式" : "開始播放後會顯示同步歌詞"))
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineSpacing(3)
                    .lineLimit(2)

                if let translated = coordinator.currentTranslatedText, !translated.isEmpty {
                    Text(translated)
                        .font(.system(size: 14, weight: .regular))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                } else if let artist = coordinator.snapshot?.artist, !artist.isEmpty {
                    Text(artist)
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            DottedPlaybackBar(progress: progress, isPlaying: coordinator.snapshot?.isPlaying == true)

            if coordinator.selectedSource == .appleMusic {
                Divider().overlay(LFDesign.hairline)
                HStack(spacing: 28) {
                    Spacer()
                    Button { coordinator.appleMusic.previousTrack() } label: {
                        Image(systemName: "backward.fill").font(.system(size: 15))
                    }
                    Button { coordinator.appleMusic.togglePlayPause() } label: {
                        Image(systemName: coordinator.snapshot?.isPlaying == true ? "pause.fill" : "play.fill")
                            .font(.system(size: 18))
                            .frame(width: 40, height: 40)
                            .background(LFDesign.subtleFill, in: Circle())
                    }
                    Button { coordinator.appleMusic.nextTrack() } label: {
                        Image(systemName: "forward.fill").font(.system(size: 15))
                    }
                    Spacer()
                }
                .foregroundStyle(.primary)
                .buttonStyle(.plain)
            }
        }
        .lfCard()
    }

    // MARK: - Display Mode Rows
    private var displayModesCard: some View {
        @Bindable var coord = coordinator
        return VStack(spacing: 0) {
            rowHeader(title: "顯示位置")

            Toggle(isOn: Binding(
                get: { coordinator.liveActivityEnabled },
                set: { coordinator.toggleLiveActivity($0) }
            )) {
                Label("鎖定畫面與動態島", systemImage: "iphone")
                    .font(.system(size: 14, weight: .regular))
            }
            .tint(LFDesign.accent)
            .padding(.vertical, 11)

            Divider().overlay(LFDesign.hairline)

            HStack {
                Label("跨 App 懸浮歌詞條", systemImage: "pip.enter")
                    .font(.system(size: 14, weight: .regular))
                Spacer()
                Button(coordinator.pipEnabled ? "關閉" : "開啟") {
                    coordinator.togglePiP()
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(coordinator.pipEnabled ? .white : .primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    coordinator.pipEnabled ? LFDesign.accent : LFDesign.subtleFill,
                    in: Capsule()
                )
                .buttonStyle(.plain)
            }
            .padding(.vertical, 10)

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

    // MARK: - Sync Delay Calibration
    private var delayCalibrationCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("同步延遲")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(coordinator.currentRoute.displayName)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(LFDesign.accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(LFDesign.accent.opacity(0.10), in: Capsule())
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("目前裝置偏移")
                        .font(.system(size: 13))
                        .foregroundStyle(.primary)
                    Spacer()
                    Text("\(Int(coordinator.currentRoute.offsetMilliseconds)) ms")
                        .font(.system(size: 13, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(
                    value: Binding(
                        get: { coordinator.currentRoute.offsetMilliseconds },
                        set: { coordinator.updateRouteOffset($0) }
                    ),
                    in: -3000...3000,
                    step: 50
                )
                .tint(LFDesign.accent)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("單曲微調")
                        .font(.system(size: 13))
                        .foregroundStyle(.primary)
                    Spacer()
                    Text("\(Int(coordinator.trackOffsetMs)) ms")
                        .font(.system(size: 13, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(
                    value: Binding(
                        get: { coordinator.trackOffsetMs },
                        set: { coordinator.updateTrackOffset($0) }
                    ),
                    in: -3000...3000,
                    step: 50
                )
                .tint(LFDesign.accent)
            }
        }
        .lfCard()
    }

    // MARK: - Quiet Action Strip
    private var quickActionsStrip: some View {
        HStack(spacing: 8) {
            actionPill(title: "提詞機", icon: "text.justify.left") { showFullScreen = true }
            actionPill(title: "換歌詞", icon: "magnifyingglass") { showSearchSheet = true }
            actionPill(title: "匯入", icon: "doc.badge.plus") { showFileImporter = true }
            actionPill(title: "分享", icon: "square.and.arrow.up") { showShareCard = true }
        }
    }

    private func actionPill(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .medium))
                Text(title)
                    .font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(LFDesign.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(LFDesign.hairline, lineWidth: 0.6))
        }
        .buttonStyle(.plain)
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

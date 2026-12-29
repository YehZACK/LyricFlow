import SwiftData
import SwiftUI
import UniformTypeIdentifiers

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
            ScrollView {
                VStack(spacing: 18) {
                    nowPlayingCard
                    displayModesCard
                    delayCalibrationCard
                    quickActionsRow
                }
                .padding()
            }
            .navigationTitle("靈動歌詞 Pro")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape.fill")
                    }
                }
            }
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

    // MARK: - Now Playing Preview
    private var nowPlayingCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(coordinator.selectedSource.rawValue, systemImage: "music.note")
                    .font(.caption.bold())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(.ultraThinMaterial, in: Capsule())
                Spacer()
                if let source = coordinator.lyrics?.sourceName {
                    Text(source)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Text(coordinator.snapshot?.title ?? "等待播放音樂")
                .font(.title3.bold())
                .lineLimit(1)

            Text(coordinator.snapshot?.artist ?? coordinator.statusMessage)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text(coordinator.currentLineText ?? (coordinator.isMarkedInstrumental ? "純音樂模式（已略過搜尋）" : "尚無同步歌詞"))
                    .font(.headline)
                    .foregroundStyle(.primary)
                if let translated = coordinator.currentTranslatedText {
                    Text(translated)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 6)

            if coordinator.selectedSource == .appleMusic {
                HStack(spacing: 28) {
                    Spacer()
                    Button { coordinator.appleMusic.previousTrack() } label: { Image(systemName: "backward.fill") }
                    Button { coordinator.appleMusic.togglePlayPause() } label: {
                        Image(systemName: coordinator.snapshot?.isPlaying == true ? "pause.circle.fill" : "play.circle.fill")
                            .font(.largeTitle)
                    }
                    Button { coordinator.appleMusic.nextTrack() } label: { Image(systemName: "forward.fill") }
                    Spacer()
                }
                .foregroundStyle(.primary)
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(.secondarySystemBackground))
        )
    }

    // MARK: - Multi-Surface Toggles
    private var displayModesCard: some View {
        @Bindable var coord = coordinator
        return VStack(spacing: 14) {
            Toggle(isOn: Binding(
                get: { coordinator.liveActivityEnabled },
                set: { coordinator.toggleLiveActivity($0) }
            )) {
                Label("動態島、鎖定畫面與 CarPlay 即時動態", systemImage: "iphone.gen3.radiowaves.left.and.right")
            }

            Divider()

            HStack {
                Label("跨 App 懸浮歌詞條（畫中畫）", systemImage: "pip.enter")
                Spacer()
                Button(coordinator.pipEnabled ? "關閉" : "開啟") {
                    coordinator.togglePiP()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }

            Divider()

            Toggle(isOn: $coord.showTranslation) {
                Label("顯示外文翻譯歌詞", systemImage: "character.book.closed")
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(.secondarySystemBackground))
        )
    }

    // MARK: - Per-Audio-Route & Per-Track Delay Calibration
    private var delayCalibrationCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("延遲自動記憶", systemImage: "slider.horizontal.3")
                    .font(.headline)
                Spacer()
                Text(coordinator.currentRoute.displayName)
                    .font(.caption)
                    .foregroundStyle(.blue)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("裝置延遲（自動依輸出切換）")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int(coordinator.currentRoute.offsetMilliseconds)) ms")
                        .font(.caption.monospacedDigit())
                }
                Slider(
                    value: Binding(
                        get: { coordinator.currentRoute.offsetMilliseconds },
                        set: { coordinator.updateRouteOffset($0) }
                    ),
                    in: -3000...3000,
                    step: 50
                )
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("單曲微調（永久記住此首歌）")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int(coordinator.trackOffsetMs)) ms")
                        .font(.caption.monospacedDigit())
                }
                Slider(
                    value: Binding(
                        get: { coordinator.trackOffsetMs },
                        set: { coordinator.updateTrackOffset($0) }
                    ),
                    in: -3000...3000,
                    step: 50
                )
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(.secondarySystemBackground))
        )
    }

    // MARK: - Quick Actions
    private var quickActionsRow: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            Button { showFullScreen = true } label: {
                Label("全螢幕提詞機", systemImage: "text.justify.left")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            Button { showSearchSheet = true } label: {
                Label("切換 / 搜尋歌詞", systemImage: "magnifyingglass")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            Button { showFileImporter = true } label: {
                Label("匯入 LRC/TTML", systemImage: "doc.badge.plus")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            Button { showShareCard = true } label: {
                Label("分享歌詞卡片", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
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
                Section("搜尋條件（已自動帶入清理後的歌名）") {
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
                }

                Section("候選版本（已依片長誤差排序）") {
                    ForEach(coordinator.candidateLyrics, id: \.id) { doc in
                        Button {
                            coordinator.selectCandidateLyric(doc)
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("\(doc.trackTitle) — \(doc.artist)")
                                    .font(.subheadline.bold())
                                Text("\(doc.sourceName) • \(doc.isSynced ? "逐句同步" : "純文字")")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("選擇歌詞版本")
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

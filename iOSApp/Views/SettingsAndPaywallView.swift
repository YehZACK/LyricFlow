import StoreKit
import SwiftUI

struct SettingsAndPaywallView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss

    @Binding var appearance: AppAppearance
    var embeddedInTab: Bool = false

    private let appVersion: String = {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.0.13"
    }()

    var body: some View {
        @Bindable var coord = coordinator
        return NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    settingsSection(title: "外觀") {
                        AppearancePicker(selection: $appearance)
                        Divider()
                        VStack(alignment: .leading, spacing: 10) {
                            Label("專輯封面", systemImage: "photo.on.rectangle")
                                .font(.system(size: 16))
                            CoverStylePicker()
                                .pickerStyle(.segmented)
                            Text("自動模式會依封面比例和四周的留白選擇版型，保留完整圖案。")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    }

                    // 一般
                    settingsSection(title: "一般") {
                        NavigationLink {
                            GeneralSettingsDetailView()
                                .environment(coordinator)
                        } label: {
                            settingsNavRow(title: "一般設定", icon: "gearshape.fill", iconBg: Color(white: 0.40))
                        }
                        .buttonStyle(.plain)

                        Divider()

                        NavigationLink {
                            DynamicIslandSettingsView()
                                .environment(coordinator)
                        } label: {
                            settingsNavRow(title: "動態島＆鎖定畫面", icon: "capsule.inset.filled", iconBg: Color(red: 0.94, green: 0.25, blue: 0.46))
                        }
                        .buttonStyle(.plain)
                    }

                    // 顯示與小工具（從主頁移入）
                    settingsSection(title: "顯示與小工具") {
                        HStack(spacing: 13) {
                            iconBadge(systemName: "square.grid.2x2.fill", color: Color(red: 0.20, green: 0.56, blue: 0.96))
                            Text("桌面小工具")
                                .font(.system(size: 16, weight: .regular))
                                .foregroundStyle(.primary)
                            Spacer()
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                coordinator.refreshHomeWidget()
                            } label: {
                                Text("立即更新")
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1)
                            }
                            .lfOfficialGlassButton(controlSize: .small)
                        }
                        .padding(.vertical, 10)
                        .padding(.horizontal, 16)

                        Divider()

                        Toggle(isOn: $coord.showTranslation) {
                            HStack(spacing: 13) {
                                iconBadge(systemName: "character.book.closed.fill", color: LFDesign.accent)
                                Text("自動繁中翻譯")
                                    .font(.system(size: 16, weight: .regular))
                                    .foregroundStyle(.primary)
                            }
                        }
                        .tint(Color(red: 0.19, green: 0.82, blue: 0.35))
                        .padding(.vertical, 11)
                        .padding(.horizontal, 16)
                    }

                    // 連結音樂 (matching Screenshot 2 blue checkmark rows + colored icons)
                    settingsSection(title: "連結音樂") {
                        ForEach(Array(MusicSource.allCases.enumerated()), id: \.element) { idx, source in
                            if idx > 0 {
                                Divider()
                            }
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                coordinator.switchSource(to: source)
                            } label: {
                                HStack(spacing: 13) {
                                    ServiceBrandIcon(source: source)
                                    Text(source.rawValue)
                                        .font(.system(size: 16, weight: .regular))
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    if coordinator.selectedSource == source {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.system(size: 21))
                                            .foregroundStyle(LFDesign.tabActiveTint)
                                    } else {
                                        Circle()
                                            .strokeBorder(Color.secondary.opacity(0.48), lineWidth: 1.5)
                                            .frame(width: 21, height: 21)
                                    }
                                }
                                .padding(.vertical, 12)
                                .padding(.horizontal, 16)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }

                        Divider()
                        NavigationLink {
                            SpotifyConnectView()
                                .environment(coordinator)
                        } label: {
                            HStack(spacing: 13) {
                                ServiceBrandIcon(source: .spotify)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(coordinator.spotify.isConnected ? "已綁定 Spotify 帳號" : "綁定 / 登入 Spotify 帳號")
                                        .font(.system(size: 15, weight: .medium))
                                        .foregroundStyle(coordinator.spotify.isConnected ? LFDesign.connected : LFDesign.accent)
                                    if !coordinator.spotify.isConnected {
                                        Text(coordinator.spotify.hasValidClientID ? "點擊進行授權登入" : "點擊填寫 Client ID 並綁定")
                                            .font(.system(size: 11))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 12)
                            .padding(.horizontal, 16)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }

                    // 聯絡我們 & 資訊
                    settingsSection(title: "聯絡我們") {
                        NavigationLink {
                            SettingsInfoPage(
                                title: "常見問題",
                                items: [
                                    ("桌面小工具沒有顯示歌詞？", "長按主畫面空白處 → 左上角「編輯／＋」→ 搜尋 AurisMUSIC 加入小工具。若歌詞未即時更新，可在設定頁「顯示與小工具」點「立即更新」。"),
                                    ("部分歌曲沒有中文翻譯？", "App 會優先匹配雙語翻譯，若歌曲較新或無翻譯資料，會自動呼叫繁中翻譯補齊。"),
                                    ("歌詞時間有一點點快或慢？", "可前往「一般設定 → 全域歌詞延遲」微調藍牙耳機或 CarPlay 延遲（毫秒）。"),
                                    ("為什麼星星不會同步到 Apple Music？", "Apple Music 寫入喜好項目需要付費開發者金鑰驗證，目前星星已改為橫向按鈕。")
                                ]
                            )
                        } label: {
                            settingsNavRow(title: "常見問題", icon: "questionmark.circle.fill", iconBg: Color(red: 0.04, green: 0.52, blue: 1.0))
                        }
                        .buttonStyle(.plain)

                        Divider()

                        NavigationLink {
                            SettingsInfoPage(
                                title: "回饋",
                                items: [
                                    ("聯絡信箱", "yehzack0111@gmail.com"),
                                    ("問題回報", "回報時可附上歌名與截圖，方便更快修正。")
                                ]
                            )
                        } label: {
                            settingsNavRow(title: "回饋", icon: "bubble.left.and.text.bubble.right.fill", iconBg: Color(red: 1.0, green: 0.58, blue: 0.0))
                        }
                        .buttonStyle(.plain)

                        Divider()

                        NavigationLink {
                            SettingsInfoPage(
                                title: "關於我們",
                                items: [
                                    ("應用程式", "AurisMUSIC"),
                                    ("目前版本", "v\(appVersion)"),
                                    ("開發者", "小豆漿 YehZACK")
                                ]
                            )
                        } label: {
                            settingsNavRow(title: "關於我們", icon: "info.circle.fill", iconBg: Color(red: 0.35, green: 0.34, blue: 0.84))
                        }
                        .buttonStyle(.plain)
                    }

                    // Version footer
                    Text("v\(appVersion)")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 8)
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)
                .padding(.bottom, 32)
            }
            .background(LFDesign.canvas.ignoresSafeArea())
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(LFDesign.canvas, for: .navigationBar)
            .toolbar {
                if !embeddedInTab {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(.primary)
                        }
                        .accessibilityLabel("關閉設定")
                    }
                }
            }
        }
        .preferredColorScheme(appearance.colorScheme)
    }

    private func settingsSection<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.leading, 14)
                .accessibilityAddTraits(.isHeader)

            VStack(spacing: 0) {
                content()
            }
            .lfGlassCard(in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
    }

    private func settingsNavRow(title: String, icon: String, iconBg: Color) -> some View {
        HStack(spacing: 13) {
            iconBadge(systemName: icon, color: iconBg)
            Text(title)
                .font(.system(size: 16, weight: .regular))
                .foregroundStyle(.primary)
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 16)
        .contentShape(Rectangle())
    }

    private func iconBadge(systemName: String, color: Color) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 28, height: 28)
            .background(color, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }

}

private struct GeneralSettingsDetailView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @State private var cacheAlertMessage: String?

    var body: some View {
        @Bindable var coord = coordinator
        return ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                // Card 1: 全域歌詞延遲 + 為 CarPlay 單獨設定延遲
                VStack(alignment: .leading, spacing: 6) {
                    VStack(spacing: 0) {
                        HStack {
                            Text("全域歌詞延遲")
                                .font(.system(size: 16, weight: .regular))
                                .foregroundStyle(.primary)
                            Spacer()
                            Text("\(Int(coordinator.globalOffsetMs))ms")
                                .font(.system(size: 15, weight: .medium).monospacedDigit())
                                .foregroundStyle(.secondary)
                                .padding(.trailing, 8)
                            Stepper("", value: $coord.globalOffsetMs, in: -3000...3000, step: 50)
                                .labelsHidden()
                        }
                        .padding(.vertical, 12)
                        .padding(.horizontal, 18)

                        Divider()

                        Toggle("為 CarPlay 單獨設定延遲", isOn: $coord.separateCarPlayOffset)
                            .font(.system(size: 16, weight: .regular))
                            .foregroundStyle(.primary)
                            .tint(Color(red: 0.19, green: 0.82, blue: 0.35))
                            .padding(.vertical, 12)
                            .padding(.horizontal, 18)

                        if coordinator.separateCarPlayOffset {
                            Divider()
                            HStack {
                                Text("CarPlay 延遲")
                                    .font(.system(size: 15, weight: .regular))
                                    .foregroundStyle(.primary)
                                Spacer()
                                Text("\(Int(coordinator.carPlayOffsetMs))ms")
                                    .font(.system(size: 14, weight: .medium).monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .padding(.trailing, 8)
                                Stepper("", value: $coord.carPlayOffsetMs, in: -3000...3000, step: 50)
                                    .labelsHidden()
                            }
                            .padding(.vertical, 12)
                            .padding(.horizontal, 18)
                        }
                    }
                    .background(cardBackground)

                    footerText("全域延遲會作用到所有歌詞，並與歌詞單獨設定的延遲疊加")
                }

                // Card 2: 強制關閉逐字歌詞
                VStack(alignment: .leading, spacing: 6) {
                    Toggle("強制關閉逐字歌詞", isOn: $coord.disableWordByWord)
                        .font(.system(size: 16, weight: .regular))
                        .foregroundStyle(.primary)
                        .tint(Color(red: 0.19, green: 0.82, blue: 0.35))
                        .padding(.vertical, 14)
                        .padding(.horizontal, 18)
                        .background(cardBackground)

                    footerText("所有歌詞都不顯示逐字歌詞效果")
                }

                // Card 3: 預設開啟全螢幕歌詞
                VStack(alignment: .leading, spacing: 6) {
                    Toggle("預設開啟全螢幕歌詞", isOn: $coord.openFullScreenOnLaunch)
                        .font(.system(size: 16, weight: .regular))
                        .foregroundStyle(.primary)
                        .tint(Color(red: 0.19, green: 0.82, blue: 0.35))
                        .padding(.vertical, 14)
                        .padding(.horizontal, 18)
                        .background(cardBackground)

                    footerText("冷啟動本應用程式時預設開啟全螢幕歌詞頁")
                }

                // Card 4: 顯示繁體中文
                VStack(alignment: .leading, spacing: 6) {
                    Toggle("顯示繁體中文", isOn: $coord.convertSimplifiedToTraditional)
                        .font(.system(size: 16, weight: .regular))
                        .foregroundStyle(.primary)
                        .tint(Color(red: 0.19, green: 0.82, blue: 0.35))
                        .padding(.vertical, 14)
                        .padding(.horizontal, 18)
                        .background(cardBackground)

                    footerText("把簡體中文歌詞轉換為繁體中文歌詞顯示")
                }

                // Card 5: 清除歌詞快取
                VStack(alignment: .leading, spacing: 6) {
                    Button {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        let count = coordinator.clearLyricsCache()
                        cacheAlertMessage = count > 0
                            ? "已清除 \(count) 首歌曲的歌詞快取，將自動重新下載最新歌詞。"
                            : "目前已無自動快取的歌詞文件。"
                    } label: {
                        Text("清除歌詞快取")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(LFDesign.tabActiveTint)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 14)
                            .padding(.horizontal, 18)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .background(cardBackground)

                    footerText("保留本機匯入的歌詞、單曲時間微調與偏好設定")
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 32)
        }
        .background(LFDesign.canvas.ignoresSafeArea())
        .navigationTitle("一般設定")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(LFDesign.canvas, for: .navigationBar)
        .alert("清除歌詞快取", isPresented: Binding(
            get: { cacheAlertMessage != nil },
            set: { if !$0 { cacheAlertMessage = nil } }
        )) {
            Button("好", role: .cancel) {}
        } message: {
            Text(cacheAlertMessage ?? "")
        }
    }

    private var cardBackground: some View {
        Color.clear
            .lfGlassCard(in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func footerText(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .regular))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 14)
            .lineSpacing(2)
    }
}

private struct SettingsInfoPage: View {
    let title: String
    let items: [(String, String)]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 12) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, pair in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(pair.0)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.primary)
                        Text(pair.1)
                            .font(.system(size: 14))
                            .foregroundStyle(.secondary)
                            .lineSpacing(3)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(LFDesign.surface)
                    )
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)
        }
        .background(LFDesign.canvas.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(LFDesign.canvas, for: .navigationBar)
    }
}


private struct SpotifyConnectView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @State private var clientIDInput: String = ""
    @State private var isConnecting = false
    @State private var statusText: String?
    @State private var copiedRedirect = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                // Status Card
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 12) {
                        ServiceBrandIcon(source: .spotify, size: 32)
                            .overlay(alignment: .bottomTrailing) {
                                if coordinator.spotify.isConnected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(.white, Color(red: 0.08, green: 0.65, blue: 0.31))
                                        .background(.black, in: Circle())
                                        .offset(x: 3, y: 3)
                                        .accessibilityHidden(true)
                                }
                            }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(coordinator.spotify.isConnected ? "已連結 Spotify" : "尚未連結 Spotify")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(.primary)
                            Text("透過 OAuth 2.0 安全授權，不會儲存你的密碼")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .lfGlassCard(in: RoundedRectangle(cornerRadius: 22, style: .continuous))

                // Client ID Input Card
                VStack(alignment: .leading, spacing: 10) {
                    Text("Spotify Client ID")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)

                    TextField("貼上你的 Spotify Client ID", text: $clientIDInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.system(size: 15, design: .monospaced))
                        .foregroundStyle(.primary)
                        .padding(12)
                        .background(Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                    Divider()

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Redirect URI（需填入 Spotify 後台）")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                            Text(coordinator.spotify.redirectURI)
                                .font(.system(size: 13, design: .monospaced))
                                .foregroundStyle(.primary)
                        }
                        Spacer()
                        Button {
                            UIPasteboard.general.string = coordinator.spotify.redirectURI
                            copiedRedirect = true
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        } label: {
                            Text(copiedRedirect ? "已複製" : "複製")
                                .font(.system(size: 12, weight: .semibold))
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                        }
                        .lfOfficialGlassButton(controlSize: .small)
                    }
                }
                .padding(18)
                .lfGlassCard(in: RoundedRectangle(cornerRadius: 22, style: .continuous))

                // Connect / Disconnect Action Button
                if coordinator.spotify.isConnected {
                    Button(role: .destructive) {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        coordinator.spotify.disconnect()
                        statusText = "已解除 Spotify 帳號綁定。"
                    } label: {
                        Text("解除綁定 Spotify")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(LFDesign.destructive)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .lfOfficialGlassButton(controlSize: .large)
                } else {
                    Button {
                        coordinator.spotify.clientID = clientIDInput.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard coordinator.spotify.hasValidClientID else {
                            statusText = "請先貼上有效的 Spotify Client ID。"
                            return
                        }
                        isConnecting = true
                        statusText = nil
                        Task {
                            do {
                                try await coordinator.spotify.authorize()
                                coordinator.switchSource(to: .spotify)
                                statusText = "綁定成功！已自動切換至 Spotify 同步。"
                            } catch {
                                statusText = "授權未完成：\(error.localizedDescription)"
                            }
                            isConnecting = false
                        }
                    } label: {
                        HStack(spacing: 8) {
                            if isConnecting {
                                ProgressView()
                            } else {
                                Image(systemName: "arrow.up.right.square")
                            }
                            Text(isConnecting ? "授權中..." : "前往 Spotify 授權登入")
                                .font(.system(size: 16, weight: .semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                    }
                    .lfOfficialGlassProminentButton(tint: Color(red: 0.12, green: 0.84, blue: 0.38), controlSize: .large)
                    .disabled(isConnecting)
                }

                if let statusText {
                    Text(statusText)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                }

                // Quick Setup Guide
                VStack(alignment: .leading, spacing: 6) {
                    Text("如何取得 Spotify Client ID？")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Text("1. 前往 developer.spotify.com/dashboard 建立 App\n2. 在 Redirect URIs 加入上方「lyricflow://spotify-callback」\n3. 複製 Client ID 貼到上方欄位，按「前往 Spotify 授權登入」即可綁定。")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineSpacing(4)
                }
                .padding(.horizontal, 8)
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)
            .padding(.bottom, 32)
        }
        .background(LFDesign.canvas.ignoresSafeArea())
        .navigationTitle("綁定 Spotify")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(LFDesign.canvas, for: .navigationBar)
        .onAppear {
            clientIDInput = coordinator.spotify.clientID
        }
    }
}

private struct DynamicIslandSettingsView: View {
    @Environment(AppCoordinator.self) private var coordinator

    var body: some View {
        @Bindable var coord = coordinator
        let accent: Color = coordinator.islandUseArtworkColor ? coordinator.artworkPalette.accent : Color(red: 0.94, green: 0.25, blue: 0.46)
        let index = coordinator.activeLineIndex ?? -1
        let lines = coordinator.lyrics?.lines ?? []
        let previous = lines.indices.contains(index - 1) ? lines[index - 1] : nil
        let line = lines.indices.contains(index) ? lines[index] : nil
        let next = lines.indices.contains(index + 1) ? lines[index + 1] : nil
        let text = line?.text ?? "跟著音樂，讓每一句歌詞輕輕滑過"
        let layout = IslandMarquee(text: text, widthMode: coordinator.islandWidthMode,
                                    fontMode: coordinator.islandFontSize)
        let translated = coordinator.lockScreenShowTranslation

        return ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                TimelineView(.periodic(from: .now, by: 0.5)) { timeline in
                    let position = coordinator.snapshot?.currentPosition(
                        at: timeline.date,
                        offsetMs: coordinator.trackOffsetMs + coordinator.effectiveGlobalAndRouteOffsetMs
                    ) ?? 0
                    let elapsed = line.map { position - $0.startTime }
                        ?? timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 6)
                    let duration = line.map { $0.endTime - $0.startTime } ?? 6
                    let step = layout.step(elapsed: elapsed, duration: duration)
                    let page = layout.page(step)
                    HStack(spacing: 0) {
                        IslandSegment(text: page.leading, layout: layout, color: coordinator.islandUseArtworkColor ? accent : .white)
                            .frame(width: layout.width)
                        Color.clear.frame(width: 98, height: 18)
                        if layout.wide {
                            IslandSegment(text: page.trailing, layout: layout, color: coordinator.islandUseArtworkColor ? accent : .white)
                                .frame(width: layout.width)
                        }
                    }
                    .animation(.easeInOut(duration: 0.35), value: step)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(.black, in: Capsule())
                    .overlay(Capsule().stroke(.white.opacity(0.22), lineWidth: 1))
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 4)

                LockLyricCard(
                    previous: previous?.text,
                    previousTranslation: translated ? previous?.translatedText : nil,
                    current: text,
                    translation: translated ? line?.translatedText : nil,
                    next: next?.text,
                    fontSize: previewLockFont,
                    tint: coordinator.islandUseArtworkColor ? accent : nil,
                    compatibilityGlass: coordinator.lockGlassCompatibility
                )
                .background(
                    LinearGradient(colors: [accent.opacity(0.38), Color.black.opacity(0.62)], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 26, style: .continuous)
                )
                .background(Color(white: 0.14), in: RoundedRectangle(cornerRadius: 26, style: .continuous))

                // Master Toggle
                VStack(spacing: 0) {
                    Toggle(isOn: Binding(
                        get: { coordinator.liveActivityEnabled },
                        set: { coordinator.toggleLiveActivity($0) }
                    )) {
                        Text("啟用動態島＆鎖定畫面歌詞")
                            .font(.system(size: 16))
                            .foregroundStyle(.primary)
                    }
                    .tint(Color(red: 0.19, green: 0.82, blue: 0.35))
                    .padding(.vertical, 14)
                    .padding(.horizontal, 16)

                    Divider()

                    Toggle(isOn: $coord.lockScreenShowTranslation) {
                        Text("顯示翻譯 (如有)")
                            .font(.system(size: 16))
                            .foregroundStyle(.primary)
                    }
                    .tint(Color(red: 0.19, green: 0.82, blue: 0.35))
                    .padding(.vertical, 14)
                    .padding(.horizontal, 16)

                    Divider()

                    #if compiler(>=6.2)
                    if #available(iOS 26.0, *) {
                        Toggle(isOn: $coord.lockGlassCompatibility) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("鎖定畫面相容模式")
                                Text("若歌詞空白或難以閱讀，改用半透明材質。")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 14)
                        .padding(.horizontal, 16)
                        Divider()
                    }
                    #endif

                    Toggle(isOn: $coord.lockScreenOnly) {
                        Text("僅限顯示鎖定畫面（隱藏動態島）")
                            .font(.system(size: 16))
                            .foregroundStyle(.primary)
                    }
                    .tint(Color(red: 0.19, green: 0.82, blue: 0.35))
                    .padding(.vertical, 14)
                    .padding(.horizontal, 16)

                    Divider()

                    HStack {
                        Text("自動關閉")
                            .font(.system(size: 16))
                            .foregroundStyle(.primary)
                        Spacer()
                        Picker("", selection: $coord.liveActivityAutoCloseSeconds) {
                            Text("不自動關閉").tag(0)
                            Text("60 秒後").tag(60)
                            Text("3 分鐘後").tag(180)
                            Text("5 分鐘後").tag(300)
                        }
                        .pickerStyle(.menu)
                        .tint(LFDesign.tabActiveTint)
                    }
                    .padding(.vertical, 9)
                    .padding(.horizontal, 16)
                }
                .lfGlassCard(in: RoundedRectangle(cornerRadius: 22, style: .continuous))

                // 動態島設置
                VStack(alignment: .leading, spacing: 8) {
                    Text("動態島設置")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                        .padding(.leading, 14)

                    VStack(spacing: 0) {
                        HStack {
                            Text("歌詞顯示長度")
                                .font(.system(size: 16))
                                .foregroundStyle(.primary)
                            Spacer()
                            Picker("", selection: $coord.islandWidthMode) {
                                Text("標準").tag("standard")
                                Text("最長").tag("max")
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 140)
                        }
                        .padding(.vertical, 12)
                        .padding(.horizontal, 16)

                        Divider()

                        HStack {
                            Text("動態島字體")
                                .font(.system(size: 16))
                                .foregroundStyle(.primary)
                            Spacer()
                            Picker("", selection: $coord.islandFontSize) {
                                Text("小").tag("small")
                                Text("標準").tag("standard")
                                Text("大").tag("large")
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 170)
                        }
                        .padding(.vertical, 12)
                        .padding(.horizontal, 16)

                        Divider()

                        Toggle(isOn: $coord.islandUseArtworkColor) {
                            Text("歌詞使用封面顏色")
                                .font(.system(size: 16))
                                .foregroundStyle(.primary)
                        }
                        .tint(Color(red: 0.19, green: 0.82, blue: 0.35))
                        .padding(.vertical, 14)
                        .padding(.horizontal, 16)

                        Divider()

                        Toggle(isOn: $coord.islandShowTranslation) {
                            Text("展開動態島時顯示翻譯")
                                .font(.system(size: 16))
                                .foregroundStyle(.primary)
                        }
                        .tint(Color(red: 0.19, green: 0.82, blue: 0.35))
                        .padding(.vertical, 14)
                        .padding(.horizontal, 16)
                    }
                    .lfGlassCard(in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                }

                Text("標準模式在鏡頭左側顯示歌詞，最長模式會延伸至右側。長句會分段滑入。實際寬度、動畫和背景更新頻率由 iOS 決定。")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 32)
        }
        .background(LFDesign.canvas.ignoresSafeArea())
        .navigationTitle("動態島＆鎖定畫面")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(LFDesign.canvas, for: .navigationBar)
    }

    private var previewLockFont: CGFloat {
        switch coordinator.islandFontSize {
        case "small": return 15
        case "large": return 20
        default: return 17
        }
    }
}

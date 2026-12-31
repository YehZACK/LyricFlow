import WidgetKit
import StoreKit
import SwiftUI

struct SettingsAndPaywallView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss

    @Binding var appearance: AppAppearance
    var embeddedInTab: Bool = false

    @State private var widgetCheck = UUID()
    @State private var widgetStatus = "點「檢查同步」確認桌面小工具能否讀取目前資料。"

    private let appVersion: String = {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.0.30"
    }()

    @MainActor private func checkWidget() async {
        guard SharedStore.container != nil else { widgetStatus = SharedStore.unavailable; return }
        widgetStatus = "正在檢查桌面小工具…"
        let installed: Bool? = await withCheckedContinuation { reply in
            WidgetCenter.shared.getCurrentConfigurations { result in
                switch result {
                case .success(let items): reply.resume(returning: items.contains { $0.kind == SharedStore.widgetKind })
                case .failure: reply.resume(returning: nil)
                }
            }
        }
        guard !Task.isCancelled else { return }
        guard let installed else { widgetStatus = "無法查詢小工具，請稍後再試。"; return }
        guard installed else {
            widgetStatus = "尚未加入桌面。長按主畫面，點「編輯」→「加入小工具」，搜尋 AurisMUSIC。"
            return
        }
        guard coordinator.refreshHomeWidget() else { widgetStatus = "無法寫入共享資料夾。"; return }
        widgetStatus = "已送出更新，等待 iOS 執行小工具…"
        for _ in 0..<20 {
            do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
            if let revision = SharedStore.lastWrite?.revision, SharedStore.acknowledged(revision) {
                widgetStatus = "已確認桌面小工具讀取資料。實際換句時間由 iOS 排程。"
                return
            }
        }
        widgetStatus = "資料已寫入，還沒收到小工具回覆。請回主畫面查看，若持續未更新，請檢查小工具簽署。"
    }

    var body: some View {
        @Bindable var coord = coordinator
        return NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    settingsSection(title: "外觀") {
                        AppearancePicker(selection: $appearance)
                        Divider()
                        NavigationLink {
                            RadioAppearanceView()
                        } label: {
                            settingsNavRow(title: "收音機配色", icon: "paintpalette.fill", iconBg: .indigo)
                        }
                        .buttonStyle(.plain)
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
                                widgetCheck = UUID()
                            } label: {
                                Text("檢查同步")
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1)
                            }
                            .lfOfficialGlassButton(controlSize: .small)
                        }
                        .padding(.vertical, 10)
                        .padding(.horizontal, 16)

                        Text(widgetStatus)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 16)
                            .padding(.bottom, 12)
                            .task(id: widgetCheck) { await checkWidget() }

                        Divider()

                        VStack(alignment: .leading, spacing: 7) {
                            Toggle("鎖定畫面與動態島歌詞", isOn: $coord.liveEnabled)
                            Text(coord.liveEnabled ? coord.liveStatus : "開啟一次即可記住。歌詞會顯示在鎖定畫面。")
                                .font(.footnote).foregroundStyle(.secondary)
                            if coord.liveEnabled {
                                Text("iOS 的「永遠允許」需由你選擇。背景暫停時可點歌詞回到 App 同步。")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        Divider()

                        Toggle(isOn: $coord.showTranslation) {
                            HStack(spacing: 13) {
                                iconBadge(systemName: "character.book.closed.fill", color: LFDesign.accent)
                                Text("外語歌詞自動翻譯成繁中")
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
                                    ("沒有顯示歌詞或一直停在「等待播放」？", "請先確認「設定 → 連結音樂」選對了目前正在播放的來源（Apple Music／Spotify／識歌模式），並確認已允許音樂權限。若播放器剛啟動，可切換一次歌曲或重新開啟 App。"),
                                    ("歌詞配錯歌，或抓到不對的版本？", "AurisMUSIC 會核對歌名、藝人、片長與 Live／Remix 等版本詞；若仍配錯，可在全螢幕播放器點選「歌詞錯誤，改看專輯」，或按「重新搜尋歌詞」重試。"),
                                    ("為什麼部分歌曲沒有繁體中文翻譯？", "中文歌依整首歌判斷，預設只顯示原文、不重複翻譯。外語歌則會優先使用來源譯文，缺少時才補上繁中翻譯；若來源暫時無法連線，仍會正常顯示原文。「顯示繁體中文」只負責簡繁字形轉換，與翻譯開關分開。"),
                                    ("找不到歌詞或純音樂會顯示什麼？", "找不到可靠歌詞、歌曲為純音樂或尚未載入時，播放器會自動改為經典大封面＋歌名／藝人與播放控制列，避免放錯歌詞或出現空白畫面。"),
                                    ("歌詞時間有一點點快或慢？", "可在「一般設定 → 全域歌詞延遲」微調毫秒數，也可開啟「為 CarPlay 單獨設定延遲」。個別歌曲亦可在播放器內做 0.5 秒級微調。"),
                                    ("Spotify 無法連線、斷開或無法控制進度？", "請至「設定 → 連結音樂 → 綁定 / 登入 Spotify 帳號」確認 Client ID 與 Redirect URI（lyricflow://spotify-callback）設定正確。部分 Spotify 遠端控制功能（例如跳轉進度）依帳號方案與裝置狀態而定。"),
                                    ("識歌模式（Shazam）為什麼不能暫停或切歌？", "識歌模式僅透過麥克風辨識環境音樂並調整本機歌詞時間軸，無法遙控外部音源播放器；一般播放模式下則不會為了動畫開啟麥克風。"),
                                    ("桌面小工具沒有顯示或沒跟著換句？", "請長按主畫面 → 左上角「編輯／＋」→ 搜尋 AurisMUSIC 加入小工具，再回設定頁「顯示與小工具 → 檢查同步」確認 App Group 資料寫入與讀取狀態。實際換句與動畫時機由 iOS WidgetKit 排程，系統可能會延遲或合併更新。"),
                                    ("鎖定畫面與動態島歌詞中斷或過期？", "可在「顯示與小工具」開啟「鎖定畫面與動態島歌詞」（預設關閉，開啟後會記住）。目前為本機 ActivityKit 機制（無 APNs 伺服器），App 進入背景過久、系統節流或權限未設為「永遠允許」時可能暫停更新，點一下歌詞回 App 即可重新同步。"),
                                    ("右上角的 ms 延遲與 MB/s 代表什麼？", "延遲（ms）是測試 LRCLIB 歌詞服務首頁的回應中位數（綠＜90、橘 90–219、紅≧220），不代表 5G 訊號強度。「全機估算 ↓ MB/s」包含裝置上所有 App 的下載流量，無法單獨拆出 Apple Music 或 Spotify 流量。"),
                                    ("左上角橘色呼吸燈代表已經連上伺服器嗎？", "橘燈表示「目前正在播放且未判定離線」的同步狀態提示，並非伺服器的即時連線證明。外圈顏色代表音樂來源（Apple Music 珊瑚紅、Spotify 翡翠綠、Shazam 寶藍），收音機內的 CD 旋轉則代表播放中。"),
                                    ("清除歌詞快取會刪掉偏好設定或本機歌詞嗎？", "不會。清除只會移除自動下載的歌詞快取，並顯示清除前後的空間大小；單曲時間微調、偏好設定與舊版匯入的本機歌詞都會保留。"),
                                    ("為什麼主畫面是淺色，但全螢幕播放器還是深色？", "這是刻意設計：主頁與設定會跟隨系統／淺色／深色，而全螢幕播放器（經典封面與歌詞模式）固定深色，以保留封面取色與閱讀對比。"),
                                    ("使用自簽工具（如 Sideloadly）安裝後小工具無效？", "重簽時主 App 與 Widget Extension 必須保留相同的 App Group（group.com.yehzack.lyricsflowz）與一致的憑證權限，否則兩者無法共用歌詞資料。"),
                                    ("為什麼星星不會同步到 Apple Music？", "Apple Music 寫入喜好項目需要付費開發者金鑰驗證，目前星星僅作本機標記用途。")
                                ]
                            )
                        } label: {
                            settingsNavRow(title: "常見問題", icon: "questionmark.circle.fill", iconBg: Color(red: 0.04, green: 0.52, blue: 1.0))
                        }
                        .buttonStyle(.plain)

                        Divider()

                        NavigationLink {
                            FeedbackView(appVersion: appVersion)
                                .environment(coordinator)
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
    @State private var cacheUsage: (count: Int, bytes: Int64) = (0, 0)

    private func formatBytes(_ bytes: Int64) -> String {
        if bytes <= 0 { return "0 KB" }
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useBytes, .useKB, .useMB]
        formatter.isAdaptive = true
        return formatter.string(fromByteCount: bytes)
    }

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
                    VStack(spacing: 0) {
                        HStack {
                            Text("目前快取佔用")
                                .font(.system(size: 14, weight: .regular))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(formatBytes(cacheUsage.bytes))（\(cacheUsage.count) 首）")
                                .font(.system(size: 14, weight: .medium).monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        .padding(.top, 12)
                        .padding(.bottom, 10)
                        .padding(.horizontal, 18)

                        Divider()

                        Button {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            let cleared = coordinator.clearLyricsCacheWithSize()
                            cacheUsage = coordinator.lyricsCacheUsage()
                            if cleared.count > 0 {
                                cacheAlertMessage = "已清除 \(cleared.count) 首歌曲的歌詞快取，共釋放 \(formatBytes(cleared.bytes))。之後播放時將自動重新下載最新歌詞。"
                            } else {
                                cacheAlertMessage = "目前已無自動快取的歌詞文件（釋放 0 KB）。"
                            }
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
                    }
                    .background(cardBackground)

                    footerText("保留舊版本機歌詞、單曲時間微調與偏好設定")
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
        .onAppear {
            cacheUsage = coordinator.lyricsCacheUsage()
        }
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

private struct FeedbackView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.openURL) private var openURL
    let appVersion: String

    private let supportEmail = "yehzack0111@gmail.com"
    @State private var showMailFallbackAlert = false
    @State private var copiedNotice: String?

    private var buildNumber: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "-"
    }

    private var diagnosticBody: String {
        let iosVersion = UIDevice.current.systemVersion
        let deviceModel = UIDevice.current.model
        let sourceName = coordinator.selectedSource.rawValue
        let trackLine: String
        if let snap = coordinator.snapshot, !snap.title.isEmpty {
            trackLine = "\(snap.title) - \(snap.artist)"
        } else {
            trackLine = "（無播放中曲目）"
        }
        return """
        請在此描述您遇到的問題（可附上截圖或錄影）：


        --------------------
        版本：AurisMUSIC v\(appVersion) (Build \(buildNumber))
        系統：iOS \(iosVersion)（\(deviceModel)）
        目前來源：\(sourceName)
        目前曲目：\(trackLine)
        """
    }

    private func composeReportEmail() {
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = supportEmail
        components.queryItems = [
            URLQueryItem(name: "subject", value: "[AurisMUSIC v\(appVersion)] 問題回報"),
            URLQueryItem(name: "body", value: diagnosticBody)
        ]
        guard let url = components.url else {
            showMailFallbackAlert = true
            return
        }
        openURL(url) { accepted in
            if !accepted {
                showMailFallbackAlert = true
            }
        }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 12) {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    UIPasteboard.general.string = supportEmail
                    copiedNotice = "已複製信箱地址：\(supportEmail)"
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("聯絡信箱")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.primary)
                        HStack {
                            Text(supportEmail)
                                .font(.system(size: 14))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Image(systemName: "doc.on.doc")
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(LFDesign.surface)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    composeReportEmail()
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Label("問題回報", systemImage: "envelope.fill")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(LFDesign.tabActiveTint)
                            Spacer()
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(LFDesign.tabActiveTint)
                        }
                        Text("點一下會自動開啟郵件畫面，並帶入版本與目前播放資訊，回報時可再附上歌名與截圖。")
                            .font(.system(size: 14))
                            .foregroundStyle(.secondary)
                            .lineSpacing(3)
                            .multilineTextAlignment(.leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(LFDesign.surface)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if let copiedNotice {
                    Text(copiedNotice)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 6)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)
            .padding(.bottom, 32)
        }
        .background(LFDesign.canvas.ignoresSafeArea())
        .navigationTitle("回饋")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(LFDesign.canvas, for: .navigationBar)
        .alert("無法開啟郵件 App", isPresented: $showMailFallbackAlert) {
            Button("複製信箱與診斷資訊") {
                UIPasteboard.general.string = "\(supportEmail)\n\n\(diagnosticBody)"
                copiedNotice = "已複製信箱與診斷資訊，請貼上至您慣用的郵件 App 寄出。"
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("這台裝置尚未設定預設郵件 App，是否複製聯絡信箱（\(supportEmail)）與診斷資訊？")
        }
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

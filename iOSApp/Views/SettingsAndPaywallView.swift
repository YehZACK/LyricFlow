import StoreKit
import SwiftUI

struct SettingsAndPaywallView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss

    private let appVersion: String = {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    }()

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    // 一般
                    settingsSection(title: "一般") {
                        NavigationLink {
                            GeneralSettingsDetailView()
                                .environment(coordinator)
                        } label: {
                            settingsNavRow(title: "一般設定", icon: "gearshape.fill", iconBg: Color(white: 0.40))
                        }
                        .buttonStyle(.plain)

                        Divider().overlay(Color.white.opacity(0.08))

                        NavigationLink {
                            DynamicIslandSettingsView()
                                .environment(coordinator)
                        } label: {
                            settingsNavRow(title: "動態島＆鎖定畫面", icon: "capsule.inset.filled", iconBg: Color(red: 0.94, green: 0.25, blue: 0.46))
                        }
                        .buttonStyle(.plain)
                    }

                    // 連結音樂 (matching Screenshot 2 blue checkmark rows + colored icons)
                    settingsSection(title: "連結音樂") {
                        ForEach(Array(MusicSource.allCases.enumerated()), id: \.element) { idx, source in
                            if idx > 0 {
                                Divider().overlay(Color.white.opacity(0.08))
                            }
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                coordinator.switchSource(to: source)
                            } label: {
                                HStack(spacing: 13) {
                                    ServiceBrandIcon(source: source)
                                    Text(source.rawValue)
                                        .font(.system(size: 16, weight: .regular))
                                        .foregroundStyle(.white)
                                    Spacer()
                                    if coordinator.selectedSource == source {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.system(size: 21))
                                            .foregroundStyle(Color(red: 0.04, green: 0.52, blue: 1.0))
                                    } else {
                                        Circle()
                                            .fill(Color.white.opacity(0.14))
                                            .frame(width: 21, height: 21)
                                    }
                                }
                                .padding(.vertical, 12)
                                .padding(.horizontal, 16)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }

                        Divider().overlay(Color.white.opacity(0.08))
                        NavigationLink {
                            SpotifyConnectView()
                                .environment(coordinator)
                        } label: {
                            HStack(spacing: 13) {
                                ServiceBrandIcon(source: .spotify)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(coordinator.spotify.isConnected ? "已綁定 Spotify 帳號" : "綁定 / 登入 Spotify 帳號")
                                        .font(.system(size: 15, weight: .medium))
                                        .foregroundStyle(coordinator.spotify.isConnected ? Color(red: 0.19, green: 0.82, blue: 0.35) : LFDesign.accent)
                                    if !coordinator.spotify.isConnected {
                                        Text(coordinator.spotify.hasValidClientID ? "點擊進行授權登入" : "點擊填寫 Client ID 並綁定")
                                            .font(.system(size: 11))
                                            .foregroundStyle(.white.opacity(0.48))
                                    }
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.32))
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
                                    ("桌面小工具沒有顯示歌詞？", "長按主畫面空白處 → 左上角「編輯／＋」→ 搜尋 LyricsFlowZ 加入小工具。若歌詞未即時更新，可在主頁點「立即更新」。"),
                                    ("部分歌曲沒有中文翻譯？", "App 會優先匹配雙語翻譯，若歌曲較新或無翻譯資料，會自動呼叫繁中翻譯補齊。"),
                                    ("歌詞時間有一點點快或慢？", "可前往「一般設定 → 全域歌詞延遲」微調藍牙耳機或 CarPlay 延遲（毫秒）。"),
                                    ("為什麼星星不會同步到 Apple Music？", "Apple Music 寫入喜好項目需要付費開發者金鑰驗證，目前星星已改為橫向按鈕。")
                                ]
                            )
                        } label: {
                            settingsNavRow(title: "常見問題", icon: "questionmark.circle.fill", iconBg: Color(red: 0.04, green: 0.52, blue: 1.0))
                        }
                        .buttonStyle(.plain)

                        Divider().overlay(Color.white.opacity(0.08))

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

                        Divider().overlay(Color.white.opacity(0.08))

                        NavigationLink {
                            SettingsInfoPage(
                                title: "關於我們",
                                items: [
                                    ("應用程式", "LyricsFlowZ"),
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
                        .foregroundStyle(.white.opacity(0.35))
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 8)
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)
                .padding(.bottom, 32)
            }
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.black, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 36, height: 36)
                            .contentShape(Circle())
                            .lfLiquidGlass(in: Circle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func settingsSection<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(0.50))
                .padding(.leading, 14)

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
                .foregroundStyle(.white)
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.32))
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
                                .foregroundStyle(.white)
                            Spacer()
                            Text("\(Int(coordinator.globalOffsetMs))ms")
                                .font(.system(size: 15, weight: .medium).monospacedDigit())
                                .foregroundStyle(.white.opacity(0.75))
                                .padding(.trailing, 8)
                            Stepper("", value: $coord.globalOffsetMs, in: -3000...3000, step: 50)
                                .labelsHidden()
                                .colorScheme(.dark)
                        }
                        .padding(.vertical, 12)
                        .padding(.horizontal, 18)

                        Divider().overlay(Color.white.opacity(0.08))

                        Toggle("為 CarPlay 單獨設定延遲", isOn: $coord.separateCarPlayOffset)
                            .font(.system(size: 16, weight: .regular))
                            .foregroundStyle(.white)
                            .tint(Color(red: 0.19, green: 0.82, blue: 0.35))
                            .padding(.vertical, 12)
                            .padding(.horizontal, 18)

                        if coordinator.separateCarPlayOffset {
                            Divider().overlay(Color.white.opacity(0.08))
                            HStack {
                                Text("CarPlay 延遲")
                                    .font(.system(size: 15, weight: .regular))
                                    .foregroundStyle(.white.opacity(0.88))
                                Spacer()
                                Text("\(Int(coordinator.carPlayOffsetMs))ms")
                                    .font(.system(size: 14, weight: .medium).monospacedDigit())
                                    .foregroundStyle(.white.opacity(0.70))
                                    .padding(.trailing, 8)
                                Stepper("", value: $coord.carPlayOffsetMs, in: -3000...3000, step: 50)
                                    .labelsHidden()
                                    .colorScheme(.dark)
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
                        .foregroundStyle(.white)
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
                        .foregroundStyle(.white)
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
                        .foregroundStyle(.white)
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
                            .foregroundStyle(Color(red: 0.18, green: 0.56, blue: 1.0))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 14)
                            .padding(.horizontal, 18)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .background(cardBackground)

                    footerText("清除自動快取的歌詞文件，該操作不會清空你手動設定的偏好")
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 32)
        }
        .background(Color.black.ignoresSafeArea())
        .navigationTitle("一般設定")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color.black, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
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
            .foregroundStyle(.white.opacity(0.45))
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
                            .foregroundStyle(.white)
                        Text(pair.1)
                            .font(.system(size: 14))
                            .foregroundStyle(.white.opacity(0.65))
                            .lineSpacing(3)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(Color(red: 0.11, green: 0.11, blue: 0.12))
                    )
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)
        }
        .background(Color.black.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color.black, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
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
                        if coordinator.spotify.isConnected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 28))
                                .foregroundStyle(Color(red: 0.11, green: 0.73, blue: 0.33))
                        } else {
                            ServiceBrandIcon(source: .spotify, size: 32)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(coordinator.spotify.isConnected ? "已連結 Spotify" : "尚未連結 Spotify")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(.white)
                            Text("透過 OAuth 2.0 安全授權，不會儲存你的密碼")
                                .font(.system(size: 12))
                                .foregroundStyle(.white.opacity(0.55))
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
                        .foregroundStyle(.white.opacity(0.55))

                    TextField("貼上你的 Spotify Client ID", text: $clientIDInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.system(size: 15, design: .monospaced))
                        .foregroundStyle(.white)
                        .padding(12)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                    Divider().overlay(Color.white.opacity(0.08))

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Redirect URI（需填入 Spotify 後台）")
                                .font(.system(size: 12))
                                .foregroundStyle(.white.opacity(0.50))
                            Text(coordinator.spotify.redirectURI)
                                .font(.system(size: 13, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.90))
                        }
                        Spacer()
                        Button {
                            UIPasteboard.general.string = coordinator.spotify.redirectURI
                            copiedRedirect = true
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        } label: {
                            Text(copiedRedirect ? "已複製" : "複製")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .lfLiquidGlass(in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(18)
                .lfGlassCard(in: RoundedRectangle(cornerRadius: 22, style: .continuous))

                // Connect / Disconnect Action Button
                if coordinator.spotify.isConnected {
                    Button {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        coordinator.spotify.disconnect()
                        statusText = "已解除 Spotify 帳號綁定。"
                    } label: {
                        Text("解除綁定 Spotify")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Color(red: 1.0, green: 0.36, blue: 0.36))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .lfLiquidGlass(in: Capsule())
                    }
                    .buttonStyle(.plain)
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
                                coordinator.spotify.startPolling()
                                statusText = "綁定成功！已自動切換至 Spotify 同步。"
                            } catch {
                                statusText = "授權未完成：\(error.localizedDescription)"
                            }
                            isConnecting = false
                        }
                    } label: {
                        HStack(spacing: 8) {
                            if isConnecting {
                                ProgressView().tint(.white)
                            } else {
                                Image(systemName: "arrow.up.right.square")
                            }
                            Text(isConnecting ? "授權中..." : "前往 Spotify 授權登入")
                                .font(.system(size: 16, weight: .semibold))
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color(red: 0.11, green: 0.73, blue: 0.33), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(isConnecting)
                }

                if let statusText {
                    Text(statusText)
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.75))
                        .padding(.horizontal, 8)
                }

                // Quick Setup Guide
                VStack(alignment: .leading, spacing: 6) {
                    Text("如何取得 Spotify Client ID？")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.65))
                    Text("1. 前往 developer.spotify.com/dashboard 建立 App\n2. 在 Redirect URIs 加入上方「lyricflow://spotify-callback」\n3. 複製 Client ID 貼到上方欄位，按「前往 Spotify 授權登入」即可綁定。")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.45))
                        .lineSpacing(4)
                }
                .padding(.horizontal, 8)
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)
            .padding(.bottom, 32)
        }
        .background(Color.black.ignoresSafeArea())
        .navigationTitle("綁定 Spotify")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color.black, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .onAppear {
            clientIDInput = coordinator.spotify.clientID
        }
    }
}


private struct ServiceBrandIcon: View {
    let source: MusicSource
    var size: CGFloat = 28

    var body: some View {
        let radius = size * (7.0 / 28.0)
        ZStack {
            switch source {
            case .appleMusic:
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.99, green: 0.36, blue: 0.44),
                                Color(red: 0.98, green: 0.13, blue: 0.24)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                // Crisp double eighth-note silhouette
                Canvas { ctx, s in
                    let w = s.width
                    let h = s.height
                    // Left & right noteheads
                    var leftHead = Path(ellipseIn: CGRect(x: w * 0.19, y: h * 0.61, width: w * 0.21, height: h * 0.16))
                    var rightHead = Path(ellipseIn: CGRect(x: w * 0.54, y: h * 0.54, width: w * 0.21, height: h * 0.16))
                    ctx.fill(leftHead, with: .color(.white))
                    ctx.fill(rightHead, with: .color(.white))
                    // Stems & angled top beam
                    var beam = Path()
                    beam.move(to: CGPoint(x: w * 0.345, y: h * 0.66))
                    beam.addLine(to: CGPoint(x: w * 0.345, y: h * 0.27))
                    beam.addLine(to: CGPoint(x: w * 0.745, y: h * 0.19))
                    beam.addLine(to: CGPoint(x: w * 0.745, y: h * 0.60))
                    beam.addLine(to: CGPoint(x: w * 0.68, y: h * 0.60))
                    beam.addLine(to: CGPoint(x: w * 0.68, y: h * 0.315))
                    beam.addLine(to: CGPoint(x: w * 0.41, y: h * 0.37))
                    beam.addLine(to: CGPoint(x: w * 0.41, y: h * 0.66))
                    beam.closeSubpath()
                    ctx.fill(beam, with: .color(.white))
                }
                .frame(width: size, height: size)

            case .spotify:
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Color.black)
                Circle()
                    .fill(Color(red: 0.11, green: 0.84, blue: 0.38))
                    .frame(width: size * 0.84, height: size * 0.84)
                Canvas { ctx, s in
                    let w = s.width
                    let h = s.height
                    // 3 classic curved Spotify sound-wave arcs
                    let arcs: [(CGPoint, CGPoint, CGPoint, CGFloat)] = [
                        (CGPoint(x: w * 0.24, y: h * 0.41), CGPoint(x: w * 0.50, y: h * 0.30), CGPoint(x: w * 0.77, y: h * 0.43), w * 0.088),
                        (CGPoint(x: w * 0.27, y: h * 0.55), CGPoint(x: w * 0.50, y: h * 0.46), CGPoint(x: w * 0.73, y: h * 0.57), w * 0.074),
                        (CGPoint(x: w * 0.30, y: h * 0.68), CGPoint(x: w * 0.49, y: h * 0.61), CGPoint(x: w * 0.69, y: h * 0.70), w * 0.062)
                    ]
                    for (start, ctrl, end, lw) in arcs {
                        var p = Path()
                        p.move(to: start)
                        p.addQuadCurve(to: end, control: ctrl)
                        ctx.stroke(p, with: .color(.black), style: StrokeStyle(lineWidth: lw, lineCap: .round))
                    }
                }
                .frame(width: size, height: size)

            case .shazam:
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.12, green: 0.67, blue: 1.0),
                                Color(red: 0.0, green: 0.46, blue: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                // Crisp white outer ring & interlocking Shazam S-hooks
                Circle()
                    .stroke(Color.white.opacity(0.95), lineWidth: size * 0.055)
                    .frame(width: size * 0.78, height: size * 0.78)
                Canvas { ctx, s in
                    let w = s.width
                    let h = s.height
                    let lw = w * 0.115
                    var topHook = Path()
                    topHook.move(to: CGPoint(x: w * 0.54, y: h * 0.29))
                    topHook.addCurve(
                        to: CGPoint(x: w * 0.34, y: h * 0.50),
                        control1: CGPoint(x: w * 0.35, y: h * 0.26),
                        control2: CGPoint(x: w * 0.28, y: h * 0.40)
                    )
                    topHook.addCurve(
                        to: CGPoint(x: w * 0.49, y: h * 0.59),
                        control1: CGPoint(x: w * 0.38, y: h * 0.56),
                        control2: CGPoint(x: w * 0.44, y: h * 0.59)
                    )
                    ctx.stroke(topHook, with: .color(.white), style: StrokeStyle(lineWidth: lw, lineCap: .round))

                    var botHook = Path()
                    botHook.move(to: CGPoint(x: w * 0.46, y: h * 0.71))
                    botHook.addCurve(
                        to: CGPoint(x: w * 0.66, y: h * 0.50),
                        control1: CGPoint(x: w * 0.65, y: h * 0.74),
                        control2: CGPoint(x: w * 0.72, y: h * 0.60)
                    )
                    botHook.addCurve(
                        to: CGPoint(x: w * 0.51, y: h * 0.41),
                        control1: CGPoint(x: w * 0.62, y: h * 0.44),
                        control2: CGPoint(x: w * 0.56, y: h * 0.41)
                    )
                    ctx.stroke(botHook, with: .color(.white), style: StrokeStyle(lineWidth: lw, lineCap: .round))
                }
                .frame(width: size, height: size)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}


private struct DynamicIslandSettingsView: View {
    @Environment(AppCoordinator.self) private var coordinator

    var body: some View {
        @Bindable var coord = coordinator
        let accent: Color = coordinator.islandUseArtworkColor ? coordinator.artworkPalette.glowTop : Color(red: 0.94, green: 0.25, blue: 0.46)
        let previewPrev = "And I regret I didn't tell you"
        let previewPrevTr = "我後悔沒告訴你。"
        let previewCur = coordinator.currentDisplayLineText
        let previewTr = coordinator.currentDisplayTranslationText
        let previewNext = "You made up your mind"

        return ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                // Live Dynamic Island Pill Preview (text-only, NO album art!)
                HStack(spacing: 10) {
                    Text(previewCur)
                        .font(.system(size: previewCompactFont, weight: .semibold))
                        .foregroundStyle(coordinator.islandUseArtworkColor ? accent : .white)
                        .lineLimit(1)
                        .frame(width: coordinator.islandWidthMode == "max" ? 210 : 140, alignment: .leading)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Color.black, in: Capsule())
                        .overlay(Capsule().stroke(Color.white.opacity(0.22), lineWidth: 1))

                    Circle()
                        .fill(Color.white.opacity(0.08))
                        .frame(width: 36, height: 36)
                        .overlay(
                            Image(systemName: "music.note")
                                .font(.system(size: 13))
                                .foregroundStyle(.white.opacity(0.45))
                        )
                        .overlay(Circle().stroke(Color.white.opacity(0.18), lineWidth: 1))
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 4)

                // Live Lock Screen Gradient Card Preview
                ZStack(alignment: .bottomTrailing) {
                    LinearGradient(
                        colors: coordinator.islandUseArtworkColor
                            ? [accent.opacity(0.75), accent.opacity(0.35), Color(red: 0.22, green: 0.14, blue: 0.34)]
                            : [Color(red: 0.20, green: 0.20, blue: 0.24), Color(red: 0.10, green: 0.10, blue: 0.12)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    VStack(spacing: 4) {
                        Text(previewPrev)
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.55))
                            .lineLimit(1)
                        if coordinator.lockScreenShowTranslation {
                            Text(previewPrevTr)
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.45))
                                .lineLimit(1)
                        }
                        Text(previewCur)
                            .font(.system(size: previewLockFont, weight: .bold))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .padding(.top, 2)
                        if coordinator.lockScreenShowTranslation, !previewTr.isEmpty {
                            Text(previewTr)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.white.opacity(0.88))
                                .lineLimit(1)
                        }
                        Text(previewNext)
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.50))
                            .lineLimit(1)
                            .padding(.top, 2)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
                    .padding(.horizontal, 16)

                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.white.opacity(0.45))
                        .padding(14)
                }
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

                // Master Toggle
                VStack(spacing: 0) {
                    Toggle(isOn: Binding(
                        get: { coordinator.liveActivityEnabled },
                        set: { coordinator.toggleLiveActivity($0) }
                    )) {
                        Text("啟用動態島＆鎖定畫面歌詞")
                            .font(.system(size: 16))
                            .foregroundStyle(.white)
                    }
                    .tint(Color(red: 0.19, green: 0.82, blue: 0.35))
                    .padding(.vertical, 14)
                    .padding(.horizontal, 16)

                    Divider().overlay(Color.white.opacity(0.08))

                    Toggle(isOn: $coord.lockScreenShowTranslation) {
                        Text("顯示翻譯 (如有)")
                            .font(.system(size: 16))
                            .foregroundStyle(.white)
                    }
                    .tint(Color(red: 0.19, green: 0.82, blue: 0.35))
                    .padding(.vertical, 14)
                    .padding(.horizontal, 16)

                    Divider().overlay(Color.white.opacity(0.08))

                    HStack {
                        Text("自動關閉")
                            .font(.system(size: 16))
                            .foregroundStyle(.white)
                        Spacer()
                        Picker("", selection: $coord.liveActivityAutoCloseSeconds) {
                            Text("不自動關閉").tag(0)
                            Text("60 秒後").tag(60)
                            Text("3 分鐘後").tag(180)
                            Text("5 分鐘後").tag(300)
                        }
                        .pickerStyle(.menu)
                        .tint(.white.opacity(0.75))
                    }
                    .padding(.vertical, 9)
                    .padding(.horizontal, 16)
                }
                .lfGlassCard(in: RoundedRectangle(cornerRadius: 22, style: .continuous))

                // 動態島設置
                VStack(alignment: .leading, spacing: 8) {
                    Text("動態島設置")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.50))
                        .padding(.leading, 14)

                    VStack(spacing: 0) {
                        HStack {
                            Text("獨立動態島寬度")
                                .font(.system(size: 16))
                                .foregroundStyle(.white)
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

                        Divider().overlay(Color.white.opacity(0.08))

                        HStack {
                            Text("動態島字體")
                                .font(.system(size: 16))
                                .foregroundStyle(.white)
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

                        Divider().overlay(Color.white.opacity(0.08))

                        Toggle(isOn: $coord.islandUseArtworkColor) {
                            Text("歌詞使用封面顏色")
                                .font(.system(size: 16))
                                .foregroundStyle(.white)
                        }
                        .tint(Color(red: 0.19, green: 0.82, blue: 0.35))
                        .padding(.vertical, 14)
                        .padding(.horizontal, 16)

                        Divider().overlay(Color.white.opacity(0.08))

                        Toggle(isOn: $coord.islandShowTranslation) {
                            Text("動態島顯示翻譯")
                                .font(.system(size: 16))
                                .foregroundStyle(.white)
                        }
                        .tint(Color(red: 0.19, green: 0.82, blue: 0.35))
                        .padding(.vertical, 14)
                        .padding(.horizontal, 16)
                    }
                    .lfGlassCard(in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                }

                Text("動態島左側採純文字顯示（不放專輯封面），方便與 Apple Music 原生封面圓圈並排；上方預覽會即時套用你的寬度、字體與配色設定。")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.45))
                    .padding(.horizontal, 10)
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 32)
        }
        .background(Color.black.ignoresSafeArea())
        .navigationTitle("動態島＆鎖定畫面")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color.black, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
    }

    private var previewCompactFont: CGFloat {
        switch coordinator.islandFontSize {
        case "small": return 11
        case "large": return 14
        default: return 12.5
        }
    }

    private var previewLockFont: CGFloat {
        switch coordinator.islandFontSize {
        case "small": return 15
        case "large": return 20
        default: return 17
        }
    }
}

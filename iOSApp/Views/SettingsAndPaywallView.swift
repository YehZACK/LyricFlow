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
                            settingsNavRow(title: "一般設定")
                        }
                        .buttonStyle(.plain)
                    }

                    // 連結音樂 (matching Screenshot 2 blue checkmark rows)
                    settingsSection(title: "連結音樂") {
                        ForEach(Array(MusicSource.allCases.enumerated()), id: \.element) { idx, source in
                            if idx > 0 {
                                Divider().overlay(Color.white.opacity(0.08))
                            }
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                coordinator.switchSource(to: source)
                            } label: {
                                HStack {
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
                                .padding(.vertical, 14)
                                .padding(.horizontal, 18)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }

                        if coordinator.selectedSource == .spotify {
                            Divider().overlay(Color.white.opacity(0.08))
                            Button {
                                Task {
                                    try? await coordinator.spotify.authorize()
                                    coordinator.spotify.startPolling()
                                }
                            } label: {
                                HStack {
                                    Text(coordinator.spotify.isConnected ? "已連結 Spotify 帳號" : "登入 Spotify 帳號")
                                        .font(.system(size: 15, weight: .medium))
                                        .foregroundStyle(LFDesign.accent)
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(.white.opacity(0.32))
                                }
                                .padding(.vertical, 14)
                                .padding(.horizontal, 18)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    // 聯絡我們 & 資訊
                    settingsSection(title: "聯絡我們") {
                        NavigationLink {
                            SettingsInfoPage(
                                title: "常見問題",
                                items: [
                                    ("鎖定畫面沒有顯示歌詞？", "請確認已在主頁開啟「鎖定畫面與動態島」，並允許 iOS 通知與即時動態權限。"),
                                    ("部分歌曲沒有中文翻譯？", "App 會優先匹配雙語翻譯，若歌曲較新或無翻譯資料，會自動呼叫繁中翻譯補齊。"),
                                    ("歌詞時間有一點點快或慢？", "可前往「一般設定 → 裝置延遲偏移」微調藍牙耳機或單曲延遲（毫秒）。"),
                                    ("為什麼星星不會同步到 Apple Music？", "Apple Music 寫入喜好項目需要付費開發者金鑰驗證，目前星星僅記錄於本機。")
                                ]
                            )
                        } label: {
                            settingsNavRow(title: "常見問題")
                        }
                        .buttonStyle(.plain)

                        Divider().overlay(Color.white.opacity(0.08))

                        NavigationLink {
                            SettingsInfoPage(
                                title: "回饋",
                                items: [
                                    ("聯絡信箱", "尚未填寫（可提供你的 Email 或 IG，我再幫你填入）"),
                                    ("問題回報", "回報時可附上歌名與截圖，方便更快修正。")
                                ]
                            )
                        } label: {
                            settingsNavRow(title: "回饋")
                        }
                        .buttonStyle(.plain)

                        Divider().overlay(Color.white.opacity(0.08))

                        NavigationLink {
                            SettingsInfoPage(
                                title: "關於我們",
                                items: [
                                    ("應用程式", "靈動歌詞 Pro (LyricFlow)"),
                                    ("目前版本", "v\(appVersion)"),
                                    ("開發者", "尚未填寫（可提供名稱或 GitHub 連結）")
                                ]
                            )
                        } label: {
                            settingsNavRow(title: "關於我們")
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
                            .frame(width: 34, height: 34)
                            .background(Color.white.opacity(0.14), in: Circle())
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
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color(red: 0.11, green: 0.11, blue: 0.12))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.06), lineWidth: 0.6)
            )
        }
    }

    private func settingsNavRow(title: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 16, weight: .regular))
                .foregroundStyle(.white)
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.32))
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 18)
        .contentShape(Rectangle())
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
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(Color(red: 0.11, green: 0.11, blue: 0.12))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.06), lineWidth: 0.6)
            )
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

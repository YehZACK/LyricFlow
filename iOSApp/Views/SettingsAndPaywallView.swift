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

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                VStack(spacing: 14) {
                    HStack {
                        Text("目前輸出裝置")
                            .font(.system(size: 15))
                            .foregroundStyle(.white)
                        Spacer()
                        Text(coordinator.currentRoute.displayName)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(LFDesign.accent)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(LFDesign.accent.opacity(0.15), in: Capsule())
                    }

                    Divider().overlay(Color.white.opacity(0.08))

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("裝置延遲偏移")
                                .font(.system(size: 15))
                                .foregroundStyle(.white)
                            Spacer()
                            Text("\(Int(coordinator.currentRoute.offsetMilliseconds)) ms")
                                .font(.system(size: 14, weight: .medium).monospacedDigit())
                                .foregroundStyle(.white.opacity(0.60))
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

                    Divider().overlay(Color.white.opacity(0.08))

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("單曲微調（永久記住）")
                                .font(.system(size: 15))
                                .foregroundStyle(.white)
                            Spacer()
                            Text("\(Int(coordinator.trackOffsetMs)) ms")
                                .font(.system(size: 14, weight: .medium).monospacedDigit())
                                .foregroundStyle(.white.opacity(0.60))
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
                .padding(18)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color(red: 0.11, green: 0.11, blue: 0.12))
                )

                Text("連線 CarPlay 或藍牙耳機時會自動記憶並切換對應的延遲偏移值。")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.45))
                    .padding(.horizontal, 12)
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)
        }
        .background(Color.black.ignoresSafeArea())
        .navigationTitle("一般設定")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color.black, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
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

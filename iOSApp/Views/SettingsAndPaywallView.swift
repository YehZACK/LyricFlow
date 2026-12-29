import StoreKit
import SwiftUI

struct SettingsAndPaywallView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                // 音樂來源設定
                Section("音樂來源") {
                    Picker("目前來源", selection: Binding(
                        get: { coordinator.selectedSource },
                        set: { coordinator.switchSource(to: $0) }
                    )) {
                        ForEach(MusicSource.allCases, id: \.self) { source in
                            Text(source.rawValue).tag(source)
                        }
                    }

                    if coordinator.selectedSource == .spotify {
                        Button(coordinator.spotify.isConnected ? "已連結 Spotify" : "登入 Spotify 帳號") {
                            Task {
                                try? await coordinator.spotify.authorize()
                                coordinator.spotify.startPolling()
                            }
                        }
                        .foregroundStyle(LFDesign.accent)
                    }
                }

                // 同步延遲設定（自首頁移入）
                Section {
                    HStack {
                        Text("目前輸出裝置")
                            .font(.subheadline)
                        Spacer()
                        Text(coordinator.currentRoute.displayName)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(LFDesign.accent)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(LFDesign.accent.opacity(0.12), in: Capsule())
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("裝置延遲偏移")
                                .font(.subheadline)
                            Spacer()
                            Text("\(Int(coordinator.currentRoute.offsetMilliseconds)) ms")
                                .font(.subheadline.weight(.medium).monospacedDigit())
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
                    .padding(.vertical, 4)

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("單曲微調（永久記住）")
                                .font(.subheadline)
                            Spacer()
                            Text("\(Int(coordinator.trackOffsetMs)) ms")
                                .font(.subheadline.weight(.medium).monospacedDigit())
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
                    .padding(.vertical, 4)
                } header: {
                    Text("同步延遲")
                } footer: {
                    Text("連線 CarPlay 或藍牙耳機時會自動記憶並切換對應的延遲偏移值。")
                }

                // 會員方案
                Section("Premium 會員") {
                    if coordinator.store.isPremium {
                        Label("已解鎖 Premium 會員", systemImage: "crown.fill")
                            .foregroundStyle(LFDesign.accent)
                    } else {
                        ForEach(coordinator.store.products, id: \.id) { product in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(product.displayName).font(.subheadline.weight(.medium))
                                    Text(product.description).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button(product.displayPrice) {
                                    Task { await coordinator.store.purchase(product) }
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(LFDesign.accent)
                                .controlSize(.small)
                            }
                        }
                    }

                    Button("回復先前購買項目") {
                        Task { await coordinator.store.restorePurchases() }
                    }
                    .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}

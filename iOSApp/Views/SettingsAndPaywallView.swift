import StoreKit
import SwiftUI

struct SettingsAndPaywallView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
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
                    }
                }

                Section("Premium 會員（StoreKit 2）") {
                    if coordinator.store.isPremium {
                        Label("已解鎖 Premium 會員", systemImage: "crown.fill")
                            .foregroundStyle(.orange)
                    } else {
                        ForEach(coordinator.store.products, id: \.id) { product in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(product.displayName).font(.subheadline.bold())
                                    Text(product.description).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button(product.displayPrice) {
                                    Task { await coordinator.store.purchase(product) }
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                            }
                        }
                    }

                    Button("回復先前購買項目") {
                        Task { await coordinator.store.restorePurchases() }
                    }
                }
            }
            .navigationTitle("設定")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}

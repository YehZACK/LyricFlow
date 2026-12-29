import Foundation
import Observation
import StoreKit

/// StoreKit 2 manager supporting Monthly, Yearly, and Lifetime (non-consumable) IAPs.
@MainActor
@Observable
public final class StoreManager {
    public static let productIDs = [
        "com.yourteam.lyricflow.monthly",
        "com.yourteam.lyricflow.yearly",
        "com.yourteam.lyricflow.lifetime"
    ]

    public var products: [Product] = []
    public var isPremium: Bool = false
    public var errorMessage: String?

    private var updatesTask: Task<Void, Never>?

    public init() {
        updatesTask = Task { await observeTransactions() }
        Task {
            await loadProducts()
            await refreshEntitlements()
        }
    }

    public func loadProducts() async {
        do {
            products = try await Product.products(for: Self.productIDs)
                .sorted { $0.price < $1.price }
        } catch {
            errorMessage = "無法載入方案：\(error.localizedDescription)"
        }
    }

    public func purchase(_ product: Product) async {
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    await transaction.finish()
                    await refreshEntitlements()
                }
            case .userCancelled, .pending:
                break
            @unknown default:
                break
            }
        } catch {
            errorMessage = "購買失敗：\(error.localizedDescription)"
        }
    }

    public func restorePurchases() async {
        try? await AppStore.sync()
        await refreshEntitlements()
    }

    public func refreshEntitlements() async {
        var unlocked = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let tx) = result,
               Self.productIDs.contains(tx.productID),
               tx.revocationDate == nil {
                unlocked = true
                break
            }
        }
        isPremium = unlocked
    }

    private func observeTransactions() async {
        for await result in Transaction.updates {
            if case .verified(let tx) = result {
                await tx.finish()
                await refreshEntitlements()
            }
        }
    }
}

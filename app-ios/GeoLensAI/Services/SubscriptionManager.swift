import Foundation
import StoreKit

@MainActor
final class SubscriptionManager: ObservableObject {
    enum SubscriptionPlan: String, CaseIterable, Identifiable {
        case free
        case proMonthly
        case proYearly

        var id: String { productID ?? "free" }

        var title: String {
            switch self {
            case .free:
                return "Free"
            case .proMonthly:
                return "Pro Monthly"
            case .proYearly:
                return "Pro Annual"
            }
        }

        var quotaText: String {
            switch self {
            case .free:
                return "Monthly quota"
            case .proMonthly, .proYearly:
                return "Unlimited while testing"
            }
        }

        var productID: String? {
            switch self {
            case .free:
                return nil
            case .proMonthly:
                return StoreKitProductIDs.proMonthly
            case .proYearly:
                return StoreKitProductIDs.proYearly
            }
        }
    }

    @Published private(set) var products: [Product] = []
    @Published private(set) var purchasedProductIDs: Set<String> = []
    @Published private(set) var subscriptionState: SubscriptionStateDTO?
    @Published private(set) var isLoading = false

    private let accountService: AccountService
    private var updatesTask: Task<Void, Never>?

    init(accountService: AccountService) {
        self.accountService = accountService
        observeTransactionUpdates()
    }

    deinit {
        updatesTask?.cancel()
    }

    func loadProducts(config: AppConfigDTO?) async {
        guard config?.billingEnabled == true else {
            products = []
            return
        }

        isLoading = true
        defer { isLoading = false }

        do {
            products = try await Product.products(for: [
                StoreKitProductIDs.proMonthly,
                StoreKitProductIDs.proYearly
            ])
        } catch {
            products = []
        }
    }

    func purchase(_ product: Product, config: AppConfigDTO?) async throws {
        guard config?.billingEnabled == true else {
            throw AccountError.signInUnavailable
        }

        let result = try await product.purchase()
        if case .success(let verification) = result,
           case .verified(let transaction) = verification {
            purchasedProductIDs.insert(transaction.productID)
            try await sync(transaction, signedTransactionInfo: verification.jwsRepresentation, restored: false)
            await transaction.finish()
        }
    }

    func restorePurchases(config: AppConfigDTO?) async throws {
        guard config?.billingEnabled == true else {
            return
        }
        try await AppStore.sync()
        await refreshEntitlements()
    }

    func refreshEntitlements() async {
        var productIDs: Set<String> = []
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result {
                productIDs.insert(transaction.productID)
                try? await sync(transaction, signedTransactionInfo: result.jwsRepresentation, restored: true)
            }
        }
        purchasedProductIDs = productIDs
    }

    func refreshSubscription() async {
        subscriptionState = try? await accountService.loadSubscription()
    }

    private func observeTransactionUpdates() {
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                guard let self else {
                    return
                }
                if case .verified(let transaction) = result {
                    await MainActor.run {
                        _ = self.purchasedProductIDs.insert(transaction.productID)
                    }
                    try? await self.sync(transaction, signedTransactionInfo: result.jwsRepresentation, restored: false)
                    await transaction.finish()
                }
            }
        }
    }

    private func sync(_ transaction: Transaction, signedTransactionInfo: String, restored: Bool) async throws {
        let payload = SubscriptionTransactionDTO(
            productID: transaction.productID,
            transactionID: String(transaction.id),
            originalTransactionID: String(transaction.originalID),
            signedTransactionInfo: signedTransactionInfo
        )
        let state = restored
            ? try await accountService.restoreSubscription(with: payload)
            : try await accountService.activateSubscription(with: payload)
        subscriptionState = state
    }
}

import Foundation

@MainActor
final class SubscriptionViewModel: ObservableObject {
    enum State: Equatable {
        case loading
        case loaded(AppConfigDTO?, UsageSummaryDTO?, SubscriptionStateDTO?)
        case failed(AppFailure)
    }

    @Published private(set) var state: State = .loading

    func load(
        accountSession: AccountSession,
        accountService: AccountService,
        subscriptionManager: SubscriptionManager
    ) async {
        state = .loading

        do {
            let config = try await accountService.loadConfig()
            let usage = try? await accountService.loadUsage()
            let subscription = try? await accountService.loadSubscription()
            await subscriptionManager.refreshSubscription()
            await subscriptionManager.loadProducts(config: config)
            state = .loaded(config, usage ?? accountSession.usage, subscription ?? accountSession.subscription)
        } catch {
            state = .failed(AppFailure.presenting(error, context: .loading))
        }
    }

    func restore(subscriptionManager: SubscriptionManager, config: AppConfigDTO?) async {
        try? await subscriptionManager.restorePurchases(config: config)
        await subscriptionManager.refreshSubscription()
    }
}

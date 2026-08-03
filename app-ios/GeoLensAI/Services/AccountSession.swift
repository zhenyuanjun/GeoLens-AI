import Foundation
import AuthenticationServices
import UIKit

@MainActor
final class AccountSession: NSObject, ObservableObject {
    @Published private(set) var identity: AccountIdentity?
    @Published private(set) var usage: UsageSummaryDTO?
    @Published private(set) var appConfig: AppConfigDTO?
    @Published private(set) var subscription: SubscriptionStateDTO?

    private let store: KeychainIdentityStore

    init(store: KeychainIdentityStore = KeychainIdentityStore()) {
        self.store = store
        identity = store.loadIdentity()
        super.init()
    }

    var isSignedIn: Bool {
        identity != nil
    }

    nonisolated func identityHeaders() -> [String: String] {
        guard let identity = KeychainIdentityStore().loadIdentity() else {
            return [:]
        }

        return ["Authorization": "Bearer \(identity.sessionToken)"]
    }

    func updateIdentity(_ identity: AccountIdentity) throws {
        try store.saveIdentity(identity)
        self.identity = identity
    }

    func updateUsage(_ usage: UsageSummaryDTO) {
        self.usage = usage
    }

    func updateConfig(_ config: AppConfigDTO) {
        appConfig = config
    }

    func updateSubscription(_ subscription: SubscriptionStateDTO) {
        self.subscription = subscription
    }

    func signOut() {
        store.clearIdentity()
        identity = nil
        usage = nil
        subscription = nil
    }
}

extension AccountSession: APIIdentityProviding {}

extension AccountSession: ASAuthorizationControllerPresentationContextProviding {
    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        let connectedScenes = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }

        let activeWindows = connectedScenes
            .filter { $0.activationState == .foregroundActive }
            .flatMap(\.windows)

        return activeWindows.first(where: \.isKeyWindow)
            ?? activeWindows.first
            ?? connectedScenes.flatMap(\.windows).first
            ?? ASPresentationAnchor()
    }
}

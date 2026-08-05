import AuthenticationServices
import Foundation

final class AccountService {
    private let apiClient: APIClient
    private let accountSession: AccountSession

    init(apiClient: APIClient, accountSession: AccountSession) {
        self.apiClient = apiClient
        self.accountSession = accountSession
    }

    @MainActor
    func signInWithApple() async throws -> AccountIdentity {
        let credential = try await requestAppleCredential()
        return try await signIn(with: credential)
    }

    @MainActor
    func signIn(with credential: ASAuthorizationAppleIDCredential) async throws -> AccountIdentity {
        guard let subject = credential.user.nilIfEmpty else {
            throw AccountError.missingAppleSubject
        }

        let identityToken = credential.identityToken.flatMap { String(data: $0, encoding: .utf8) }
        let displayName = [credential.fullName?.givenName, credential.fullName?.familyName]
            .compactMap { $0?.nilIfEmpty }
            .joined(separator: " ")
            .nilIfEmpty

        let tokenParts = identityToken?.split(separator: ".").count ?? 0
        print("[GeoLensAI][AppleAuth] credential received subjectPresent=true identityTokenPresent=\(identityToken != nil) identityTokenLength=\(identityToken?.count ?? 0) jwtParts=\(tokenParts) emailPresent=\(credential.email?.nilIfEmpty != nil) namePresent=\(displayName != nil)")

        let response = try await apiClient.send(
            .authApple,
            body: AppleAuthRequestDTO(
                subject: subject,
                email: credential.email?.nilIfEmpty,
                name: displayName,
                identityToken: identityToken
            ),
            responseType: BackendUserDTO.self
        )
        let identity = response.identity
        print("[GeoLensAI][AppleAuth] backend authentication succeeded userID=\(identity.userID.uuidString)")
        try accountSession.updateIdentity(identity)
        return identity
    }

    func loadCurrentUser() async throws -> AccountIdentity {
        let response = try await apiClient.send(.authMe, responseType: BackendUserDTO.self)
        let identity = response.identity
        await MainActor.run {
            try? accountSession.updateIdentity(identity)
        }
        return identity
    }

    func loadUsage() async throws -> UsageSummaryDTO {
        let usage = try await apiClient.send(.usageMe, responseType: UsageSummaryDTO.self)
        await MainActor.run {
            accountSession.updateUsage(usage)
        }
        return usage
    }

    func loadConfig() async throws -> AppConfigDTO {
        let config = try await apiClient.send(.appConfig, responseType: AppConfigDTO.self)
        await MainActor.run {
            accountSession.updateConfig(config)
        }
        return config
    }

    func loadSubscription() async throws -> SubscriptionStateDTO {
        let subscription = try await apiClient.send(.subscriptionMe, responseType: SubscriptionStateDTO.self)
        await MainActor.run {
            accountSession.updateSubscription(subscription)
        }
        return subscription
    }

    func deleteAccount() async throws {
        _ = try await apiClient.send(.deleteAccount, responseType: EmptyResponse.self)
        await MainActor.run {
            accountSession.signOut()
        }
    }

    @MainActor
    @discardableResult
    func validateStoredAppleCredentialState() async -> Bool {
        guard let appleSubject = accountSession.identity?.appleSubject else {
            return true
        }

        let credentialState = await appleCredentialState(for: appleSubject)
        switch credentialState {
        case .authorized:
            return true
        case .revoked, .notFound, .transferred:
            accountSession.signOut()
            return false
        @unknown default:
            return true
        }
    }

    func activateSubscription(with transaction: SubscriptionTransactionDTO) async throws -> SubscriptionStateDTO {
        let subscription = try await apiClient.send(
            .activateSubscription,
            body: transaction,
            responseType: SubscriptionStateDTO.self
        )
        await MainActor.run {
            accountSession.updateSubscription(subscription)
        }
        return subscription
    }

    func restoreSubscription(with transaction: SubscriptionTransactionDTO) async throws -> SubscriptionStateDTO {
        let subscription = try await apiClient.send(
            .restoreSubscription,
            body: transaction,
            responseType: SubscriptionStateDTO.self
        )
        await MainActor.run {
            accountSession.updateSubscription(subscription)
        }
        return subscription
    }

    @MainActor
    private func requestAppleCredential() async throws -> ASAuthorizationAppleIDCredential {
        try await withCheckedThrowingContinuation { continuation in
            let provider = ASAuthorizationAppleIDProvider()
            let request = provider.createRequest()
            request.requestedScopes = [.fullName, .email]

            let delegate = AppleAuthorizationDelegate { result in
                continuation.resume(with: result)
            }
            let controller = ASAuthorizationController(authorizationRequests: [request])
            controller.delegate = delegate
            controller.presentationContextProvider = accountSession
            AppleAuthorizationDelegateStore.shared.retain(delegate, for: controller)
            controller.performRequests()
        }
    }

    private func appleCredentialState(for userID: String) async -> ASAuthorizationAppleIDProvider.CredentialState {
        await withCheckedContinuation { continuation in
            ASAuthorizationAppleIDProvider().getCredentialState(forUserID: userID) { state, _ in
                continuation.resume(returning: state)
            }
        }
    }
}

@MainActor
private final class AppleAuthorizationDelegate: NSObject, ASAuthorizationControllerDelegate {
    private let completion: (Result<ASAuthorizationAppleIDCredential, Error>) -> Void

    init(completion: @escaping (Result<ASAuthorizationAppleIDCredential, Error>) -> Void) {
        self.completion = completion
    }

    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithAuthorization authorization: ASAuthorization
    ) {
        AppleAuthorizationDelegateStore.shared.release(for: controller)
        guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential else {
            completion(.failure(AccountError.signInUnavailable))
            return
        }
        completion(.success(credential))
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        AppleAuthorizationDelegateStore.shared.release(for: controller)
        completion(.failure(error))
    }
}

@MainActor
private final class AppleAuthorizationDelegateStore {
    static let shared = AppleAuthorizationDelegateStore()
    private var delegates: [ObjectIdentifier: AppleAuthorizationDelegate] = [:]

    func retain(_ delegate: AppleAuthorizationDelegate, for controller: ASAuthorizationController) {
        delegates[ObjectIdentifier(controller)] = delegate
    }

    func release(for controller: ASAuthorizationController) {
        delegates.removeValue(forKey: ObjectIdentifier(controller))
    }
}

private extension String {
    var nilIfEmpty: String? {
        let value = trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}

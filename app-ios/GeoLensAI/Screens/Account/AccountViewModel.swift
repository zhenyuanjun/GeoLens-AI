import Foundation
import AuthenticationServices

@MainActor
final class AccountViewModel: ObservableObject {
    enum State: Equatable {
        case loading
        case signedOut
        case loaded(AccountIdentity?, UsageSummaryDTO, SubscriptionStateDTO?)
        case failed(AppFailure)
    }

    @Published private(set) var state: State = .loading
    @Published private(set) var isSigningIn = false
    @Published var email = ""
    @Published var password = ""
    @Published var showsPassword = false
    @Published private(set) var loginMessage: LoginMessage?

    enum LoginMessage: Equatable {
        case success(String)
        case failure(String)
        case info(String)

        var text: String {
            switch self {
            case .success(let text), .failure(let text), .info(let text):
                return text
            }
        }

        var systemImage: String {
            switch self {
            case .success:
                return "checkmark.circle"
            case .failure:
                return "exclamationmark.triangle"
            case .info:
                return "info.circle"
            }
        }
    }

    func load(accountSession: AccountSession, accountService: AccountService, appleSignInEnabled: Bool) async {
        guard appleSignInEnabled else {
            accountSession.signOut()
            loginMessage = .info("Sign in with Apple will be available after Apple Developer setup is complete.")
            state = .signedOut
            refreshPublicConfig(accountService: accountService)
            return
        }

        guard accountSession.identity != nil else {
            state = .signedOut
            refreshPublicConfig(accountService: accountService)
            return
        }

        state = .loading

        do {
            _ = try? await accountService.loadConfig()

            if accountSession.identity != nil {
                let isStillAuthorized = await accountService.validateStoredAppleCredentialState()
                if !isStillAuthorized {
                    loginMessage = .info("Your Apple session expired. Sign in again to continue.")
                    state = .signedOut
                    return
                }
            }

            let identity = try await accountService.loadCurrentUser()
            let usage = try await accountService.loadUsage()
            let subscription = try? await accountService.loadSubscription()
            state = .loaded(identity, usage, subscription ?? accountSession.subscription)
        } catch is CancellationError {
            state = accountSession.identity == nil ? .signedOut : .loading
        } catch {
            if Self.isUnauthorized(error) {
                accountSession.signOut()
                loginMessage = .info("Your session expired. Sign in again to continue.")
                state = .signedOut
                return
            }

            if accountSession.identity == nil {
                state = .signedOut
            } else {
                state = .failed(AppFailure.presenting(error, context: .loading))
            }
        }
    }

    func signIn(accountSession: AccountSession, accountService: AccountService) async {
        isSigningIn = true
        defer { isSigningIn = false }

        do {
            _ = try await accountService.signInWithApple()
            loginMessage = .success("Signed in successfully.")
            await load(accountSession: accountSession, accountService: accountService, appleSignInEnabled: true)
        } catch is CancellationError {
        } catch {
            loginMessage = .failure(AppFailure.presenting(error, context: .loading).displayMessage)
            state = .signedOut
        }
    }

    func signIn(
        credential: ASAuthorizationAppleIDCredential,
        accountSession: AccountSession,
        accountService: AccountService
    ) async {
        isSigningIn = true
        defer { isSigningIn = false }

        do {
            _ = try await accountService.signIn(with: credential)
            loginMessage = .success("Signed in successfully.")
            await load(accountSession: accountSession, accountService: accountService, appleSignInEnabled: true)
        } catch {
            loginMessage = .failure(AppFailure.presenting(error, context: .loading).displayMessage)
            state = .signedOut
        }
    }

    func submitPasswordSignIn() {
        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleanEmail.contains("@"), cleanEmail.contains(".") else {
            loginMessage = .failure("Enter a valid email address.")
            return
        }
        guard password.count >= 8 else {
            loginMessage = .failure("Password must be at least 8 characters.")
            return
        }
        loginMessage = .info("Email and password sign-in is not available for this release. Use Sign in with Apple.")
    }

    func forgotPassword() {
        loginMessage = .info("Password reset will be available when email sign-in launches. Use Sign in with Apple for this release.")
    }

    func resendVerification() {
        loginMessage = .info("Verification email is only needed for future email accounts. Use Sign in with Apple for this release.")
    }

    func reportSignInFailure(_ error: Error) {
        loginMessage = .failure(AppFailure.presenting(error, context: .loading).displayMessage)
        state = .signedOut
    }

    func signOut(accountSession: AccountSession) {
        accountSession.signOut()
        state = .signedOut
    }

    private static func isUnauthorized(_ error: Error) -> Bool {
        guard case APIError.requestFailed(let statusCode, _) = error else {
            return false
        }

        return statusCode == 401 || statusCode == 403
    }

    private func refreshPublicConfig(accountService: AccountService) {
        Task {
            _ = try? await accountService.loadConfig()
        }
    }
}

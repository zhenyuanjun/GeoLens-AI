import AuthenticationServices
import SwiftUI

struct AccountView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @StateObject private var viewModel = AccountViewModel()
    @FocusState private var focusedLoginField: LoginField?

    private enum LoginField {
        case email
        case password
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                PageHeader(
                    title: "Account",
                    subtitle: "Identity, plan, and AI usage",
                    systemImage: "person.crop.circle"
                )

                content
                    .padding(.horizontal)
            }
            .padding(.bottom, 24)
        }
        .background(Color(.systemGroupedBackground))
        .task {
            await viewModel.load(
                accountSession: environment.accountSession,
                accountService: environment.accountService,
                appleSignInEnabled: environment.configuration.appleSignInEnabled
            )
        }
        .refreshable {
            await viewModel.load(
                accountSession: environment.accountSession,
                accountService: environment.accountService,
                appleSignInEnabled: environment.configuration.appleSignInEnabled
            )
        }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .loading:
            SectionBlock(title: "Account", systemImage: "clock") {
                LoadingState(message: "Loading account")
            }
        case .signedOut:
            signedOutContent
        case .loaded(let identity, let usage, let subscription):
            accountContent(identity: identity, usage: usage, subscription: subscription)
        case .failed(let failure):
            VStack(spacing: 12) {
                EmptyState(
                    title: failure.title,
                    message: failure.displayMessage,
                    systemImage: "wifi.exclamationmark"
                )

                PrimaryButton(title: failure.primaryActionTitle, systemImage: "arrow.clockwise") {
                    Task {
                        await viewModel.load(
                            accountSession: environment.accountSession,
                            accountService: environment.accountService,
                            appleSignInEnabled: environment.configuration.appleSignInEnabled
                        )
                    }
                }
            }
        }
    }

    private var signedOutContent: some View {
        VStack(spacing: 14) {
            LoginBrandCard(
                isTestingMode: environment.accountSession.appConfig?.billingEnabled == false
            )

            SectionBlock(title: "Sign In", systemImage: "person.badge.key") {
                loginForm
            }

            usagePreview
        }
    }

    private var loginForm: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Email and password sign-in is not available for this release.", systemImage: "lock.slash")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))

            LoginTextField(
                title: "Email",
                text: $viewModel.email,
                systemImage: "envelope",
                isSecure: false,
                showsPassword: .constant(false)
            )
            .keyboardType(.emailAddress)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.next)
            .focused($focusedLoginField, equals: .email)
            .onSubmit { focusedLoginField = .password }
            .disabled(true)

            LoginTextField(
                title: "Password",
                text: $viewModel.password,
                systemImage: "lock",
                isSecure: true,
                showsPassword: $viewModel.showsPassword
            )
            .textContentType(.password)
            .submitLabel(.go)
            .focused($focusedLoginField, equals: .password)
            .onSubmit {
                focusedLoginField = nil
                viewModel.submitPasswordSignIn()
            }
            .disabled(true)

            HStack {
                Button("Forgot Password") {
                    viewModel.forgotPassword()
                }
                Spacer()
                Button("Resend Verification") {
                    viewModel.resendVerification()
                }
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.teal)
            .disabled(true)

            Button {
                focusedLoginField = nil
                viewModel.submitPasswordSignIn()
            } label: {
                Label("Continue", systemImage: "arrow.right.circle")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.teal)
            .disabled(true)

            HStack {
                Rectangle()
                    .frame(height: 1)
                    .foregroundStyle(Color(.separator))
                Text("or")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Rectangle()
                    .frame(height: 1)
                    .foregroundStyle(Color(.separator))
            }

            if environment.configuration.appleSignInEnabled {
                ZStack {
                    SignInWithAppleButton(.signIn) { request in
                        request.requestedScopes = [.fullName, .email]
                    } onCompletion: { result in
                        switch result {
                        case .success(let authorization):
                            if let credential = authorization.credential as? ASAuthorizationAppleIDCredential {
                                Task {
                                    await viewModel.signIn(
                                        credential: credential,
                                        accountSession: environment.accountSession,
                                        accountService: environment.accountService
                                    )
                                }
                            }
                        case .failure(let error):
                            viewModel.reportSignInFailure(error)
                        }
                    }
                    .signInWithAppleButtonStyle(.black)
                    .frame(height: 48)
                    .disabled(viewModel.isSigningIn)

                    if viewModel.isSigningIn {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.black.opacity(0.78))
                        HStack(spacing: 10) {
                            ProgressView()
                                .tint(.white)
                            Text("Signing in")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                        }
                    }
                }
                .frame(height: 48)
            } else {
                Label("Sign in with Apple is disabled for this local build.", systemImage: "person.badge.key")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
            }

            if let message = viewModel.loginMessage {
                LoginFeedbackRow(message: message) {
                    Task {
                        await viewModel.signIn(
                            accountSession: environment.accountSession,
                            accountService: environment.accountService
                        )
                    }
                }
            }

            HStack(spacing: 16) {
                Link("Privacy Policy", destination: LegalLinks.privacyPolicy)
                Link("Terms", destination: LegalLinks.termsOfService)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
        }
    }

    private var usagePreview: some View {
        SectionBlock(title: "Usage", systemImage: "chart.bar") {
            Text("Usage appears after GeoLens AI reaches the backend.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func accountContent(identity: AccountIdentity?, usage: UsageSummaryDTO, subscription: SubscriptionStateDTO?) -> some View {
        VStack(spacing: 14) {
            SectionBlock(title: "Signed In", systemImage: "person.crop.circle.badge.checkmark") {
                AccountIdentityRow(identity: identity)
            }

            SectionBlock(title: "Current Plan", systemImage: "rectangle.stack.badge.person.crop") {
                UsageSummaryCard(usage: usage, subscription: subscription)
            }

            NavigationLink {
                SubscriptionView()
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "rectangle.stack.badge.person.crop")
                        .foregroundStyle(.teal)
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("View Plan")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text(usage.billingEnabled ? "Manage subscription options" : "Testing Mode: subscriptions disabled")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.bold())
                        .foregroundStyle(.tertiary)
                }
                .padding(12)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
            }
            .buttonStyle(.plain)

            NavigationLink {
                SettingsView()
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "slider.horizontal.3")
                        .foregroundStyle(.teal)
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Settings")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text("Field setup, photo defaults, and measurement preferences")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.bold())
                        .foregroundStyle(.tertiary)
                }
                .padding(12)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
            }
            .buttonStyle(.plain)

            Button(role: .destructive) {
                viewModel.signOut(accountSession: environment.accountSession)
            } label: {
                Label("Sign Out", systemImage: "rectangle.portrait.and.arrow.right")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
    }
}

private struct LoginBrandCard: View {
    let isTestingMode: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                Image(systemName: "mountain.2.circle.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(.teal)
                Spacer()
                if isTestingMode {
                    Label("Testing Mode", systemImage: "testtube.2")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Color.orange.opacity(0.12), in: Capsule())
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("GeoLens AI")
                    .font(.title2.bold())
                Text("Sign in to sync identity, plan access, usage, and reports.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text("Capture field photos, analyze samples with AI, and preserve decisions for reporting.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
    }
}

private struct LoginTextField: View {
    let title: String
    @Binding var text: String
    let systemImage: String
    let isSecure: Bool
    @Binding var showsPassword: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage)
                .foregroundStyle(.secondary)
                .frame(width: 22)
            Group {
                if isSecure && !showsPassword {
                    SecureField(title, text: $text)
                } else {
                    TextField(title, text: $text)
                }
            }
            .textContentType(isSecure ? .password : .emailAddress)

            if isSecure {
                Button {
                    showsPassword.toggle()
                } label: {
                    Image(systemName: showsPassword ? "eye.slash" : "eye")
                        .foregroundStyle(.secondary)
                }
                .accessibilityLabel(showsPassword ? "Hide password" : "Show password")
            }
        }
        .padding(12)
        .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
    }
}

private struct LoginFeedbackRow: View {
    let message: AccountViewModel.LoginMessage
    let retry: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: message.systemImage)
                .foregroundStyle(color)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 6) {
                Text(message.text)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if case .failure = message {
                    Button("Try Again", action: retry)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.teal)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
    }

    private var color: Color {
        switch message {
        case .success:
            return .teal
        case .failure:
            return .orange
        case .info:
            return .secondary
        }
    }
}

struct AccountIdentityRow: View {
    let identity: AccountIdentity?

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "person.crop.circle.fill")
                .font(.title2)
                .foregroundStyle(.teal)
                .frame(width: 32)

            VStack(alignment: .leading, spacing: 3) {
                Text(identity?.displayName.nilIfEmpty ?? "GeoLens User")
                    .font(.subheadline.weight(.semibold))
                Text(identity?.email.nilIfEmpty ?? "Signed in on this device")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)
        }
    }
}

struct UsageSummaryCard: View {
    let usage: UsageSummaryDTO
    let subscription: SubscriptionStateDTO?

    private static let expirationFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(subscription?.displayPlanName ?? usage.displayPlanName)
                        .font(.headline)
                    Text(subscription?.displayStatus ?? (usage.billingEnabled ? "Current plan" : "Testing Mode"))
                        .font(.caption)
                        .foregroundStyle(usage.billingEnabled ? Color.secondary : Color.orange)
                }

                Spacer()

                Text(usage.unlimitedAccess ? "∞" : "\(usage.remainingQuota)")
                    .font(.title2.monospacedDigit().weight(.bold))
                    .foregroundStyle(usage.isQuotaExhausted ? .orange : .teal)
            }

            ProgressView(
                value: Double(min(usage.currentMonthUsage, usage.monthlyAIQuota)),
                total: Double(max(usage.monthlyAIQuota, 1))
            )
            .tint(usage.isQuotaExhausted ? .orange : .teal)

            HStack {
                UsageMetric(title: "Used", value: "\(usage.currentMonthUsage)")
                Spacer()
                UsageMetric(title: "Monthly", value: usage.unlimitedAccess ? "Unlimited" : "\(usage.monthlyAIQuota)")
                Spacer()
                UsageMetric(title: "Remaining", value: usage.unlimitedAccess ? "Unlimited" : "\(usage.remainingQuota)")
            }

            if let subscription {
                Divider()
                HStack {
                    Text("Expiration")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(subscription.expiresAt.map { Self.expirationFormatter.string(from: $0) } ?? "None")
                        .font(.caption.weight(.semibold))
                }
            }
        }
    }
}

private struct UsageMetric: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.subheadline.monospacedDigit().weight(.semibold))
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }
}

private extension String {
    var nilIfEmpty: String? {
        let value = trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}

import SwiftUI
import UIKit

struct SubscriptionView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @StateObject private var viewModel = SubscriptionViewModel()

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                PageHeader(
                    title: "Subscription",
                    subtitle: "Plans and billing readiness",
                    systemImage: "rectangle.stack.badge.person.crop"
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
                subscriptionManager: environment.subscriptionManager
            )
        }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .loading:
            SectionBlock(title: "Plans", systemImage: "clock") {
                LoadingState(message: "Loading plans")
            }
        case .loaded(let config, let usage, let subscription):
            VStack(spacing: 14) {
                if config?.billingEnabled != true {
                    TestingModeBanner()
                }

                SectionBlock(title: "Current Plan", systemImage: "person.crop.circle.badge.checkmark") {
                    CurrentPlanRow(usage: usage, subscription: subscription, config: config)
                }

                SectionBlock(title: "Subscription Status", systemImage: "calendar.badge.clock") {
                    SubscriptionStatusRows(subscription: subscription, billingEnabled: config?.billingEnabled == true)
                }

                SectionBlock(title: "Compare Plans", systemImage: "list.bullet.rectangle") {
                    PlanComparisonView(billingEnabled: config?.billingEnabled == true)
                }

                Button {
                    Task {
                        await viewModel.restore(
                            subscriptionManager: environment.subscriptionManager,
                            config: config
                        )
                    }
                } label: {
                    Label("Restore Purchases", systemImage: "arrow.clockwise")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(config?.billingEnabled != true)

                Button {
                    if let url = URL(string: "https://apps.apple.com/account/subscriptions") {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Label("Manage Subscription", systemImage: "gearshape")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(config?.billingEnabled != true)
            }
        case .failed(let failure):
            VStack(spacing: 12) {
                EmptyState(title: failure.title, message: failure.displayMessage, systemImage: "wifi.exclamationmark")

                PrimaryButton(title: failure.primaryActionTitle, systemImage: "arrow.clockwise") {
                    Task {
                        await viewModel.load(
                            accountSession: environment.accountSession,
                            accountService: environment.accountService,
                            subscriptionManager: environment.subscriptionManager
                        )
                    }
                }
            }
        }
    }
}

private struct TestingModeBanner: View {
    var body: some View {
        SectionBlock(title: "Testing Mode", systemImage: "testtube.2") {
            VStack(alignment: .leading, spacing: 6) {
                Text("Subscriptions are currently disabled.")
                    .font(.subheadline.weight(.semibold))
                Text("Internal testers receive Pro access automatically.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct CurrentPlanRow: View {
    let usage: UsageSummaryDTO?
    let subscription: SubscriptionStateDTO?
    let config: AppConfigDTO?

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(subscription?.displayPlanName ?? usage?.displayPlanName ?? "Free")
                    .font(.headline)
                Text(config?.billingEnabled == true ? "Billing enabled" : "Testing Mode")
                    .font(.caption)
                    .foregroundStyle(config?.billingEnabled == true ? Color.teal : Color.orange)
            }

            Spacer()

            Text(usage?.unlimitedAccess == true ? "Unlimited" : "\(usage?.remainingQuota ?? 0) left")
                .font(.subheadline.monospacedDigit().weight(.semibold))
                .foregroundStyle(.teal)
        }
    }
}

private struct SubscriptionStatusRows: View {
    let subscription: SubscriptionStateDTO?
    let billingEnabled: Bool

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter
    }()

    var body: some View {
        VStack(spacing: 10) {
            DetailRow(
                title: "Status",
                value: subscription?.displayStatus ?? (billingEnabled ? "Not active" : "Testing Mode")
            )
            DetailRow(
                title: "Expiration",
                value: subscription?.expiresAt.map { Self.dateFormatter.string(from: $0) } ?? "None"
            )
            DetailRow(
                title: "Auto-renew",
                value: subscription?.autoRenew == true ? "On" : "Off"
            )
        }
    }
}

private struct DetailRow: View {
    let title: String
    let value: String

    var body: some View {
        HStack {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.trailing)
        }
    }
}

private struct PlanComparisonView: View {
    let billingEnabled: Bool

    var body: some View {
        VStack(spacing: 10) {
            PlanRow(title: "Free", quota: "Monthly quota", features: "Core scan workflow")
            PlanRow(title: "Pro Monthly", quota: "Higher AI access", features: "Advanced usage and future Pro tools")
            PlanRow(title: "Pro Annual", quota: "Best value", features: "Annual Pro access when billing launches")

            if !billingEnabled {
                Text("Payment buttons are hidden until billing is enabled.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

private struct PlanRow: View {
    let title: String
    let quota: String
    let features: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: title == "Free" ? "circle" : "sparkles")
                .foregroundStyle(title == "Free" ? Color.secondary : Color.teal)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(quota)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(features)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
    }
}

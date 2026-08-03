import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @Environment(\.dismiss) private var dismiss
    @State private var showsDeleteConfirmation = false
    @State private var isDeletingAccount = false
    @State private var deletionFailure: AppFailure?
    @State private var deletionMessage: String?

    var body: some View {
        List {
            Section("Workspace") {
                SettingsRow(title: "GeoLens AI", subtitle: "Field sample analysis", systemImage: "mountain.2")
            }

            Section("Account") {
                SettingsRow(
                    title: "Signed in as",
                    subtitle: environment.accountSession.identity?.displayName ?? "Not signed in",
                    systemImage: "person.crop.circle"
                )
                SettingsRow(
                    title: "Current plan",
                    subtitle: environment.accountSession.usage?.displayPlanName ?? "Not loaded",
                    systemImage: "rectangle.stack"
                )
                SettingsRow(
                    title: "Remaining analyses",
                    subtitle: environment.accountSession.usage.map { $0.unlimitedAccess ? "Unlimited" : "\($0.remainingQuota)" } ?? "Not loaded",
                    systemImage: "sparkles"
                )
                if environment.accountSession.appConfig?.billingEnabled == false {
                    SettingsRow(title: "Billing", subtitle: "Testing Mode", systemImage: "testtube.2")
                }
                Button(role: .destructive) {
                    environment.accountSession.signOut()
                } label: {
                    Label("Sign Out", systemImage: "rectangle.portrait.and.arrow.right")
                }
                .disabled(environment.accountSession.identity == nil)
            }

            Section {
                Button(role: .destructive) {
                    showsDeleteConfirmation = true
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "trash")
                            .frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Delete Account")
                            Text("Permanently remove your account and saved GeoLens AI data.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .disabled(environment.accountSession.identity == nil || isDeletingAccount)

                if isDeletingAccount {
                    LoadingState(message: "Deleting account")
                }

                if let deletionMessage {
                    SettingsStatusRow(message: deletionMessage, systemImage: "checkmark.circle", color: .teal)
                }

                if let deletionFailure {
                    SettingsStatusRow(message: deletionFailure.displayMessage, systemImage: "exclamationmark.triangle", color: .orange)
                    Button(deletionFailure.primaryActionTitle) {
                        Task {
                            await deleteAccount()
                        }
                    }
                    .disabled(isDeletingAccount)
                }
            } header: {
                Text("Delete Account")
            } footer: {
                Text("This removes your account identity, projects, samples, reports, usage history, and subscription records from GeoLens AI. This device is signed out after deletion is confirmed.")
            }

            Section("Photo Defaults") {
                SettingsRow(title: "Microscope magnification", subtitle: "200×", systemImage: "scope")
                SettingsRow(title: "Lighting", subtitle: "Even LED lighting", systemImage: "lightbulb")
                SettingsRow(title: "Device", subtitle: "iPhone camera or microscope", systemImage: "iphone")
            }

            Section("Measurements") {
                SettingsRow(title: "Units", subtitle: "Metric", systemImage: "ruler")
            }
        }
        .navigationTitle("Settings")
        .alert("Delete Account?", isPresented: $showsDeleteConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Delete Account", role: .destructive) {
                Task {
                    await deleteAccount()
                }
            }
            .disabled(isDeletingAccount)
        } message: {
            Text("This cannot be undone. Your account and saved GeoLens AI data will be permanently deleted.")
        }
        .task {
            _ = try? await environment.accountService.loadUsage()
        }
    }

    private func deleteAccount() async {
        isDeletingAccount = true
        deletionFailure = nil
        deletionMessage = nil
        defer { isDeletingAccount = false }

        do {
            try await environment.accountService.deleteAccount()
            deletionMessage = "Account deleted."
            dismiss()
        } catch {
            deletionFailure = AppFailure.presenting(error, context: .delete)
        }
    }
}

private struct SettingsRow: View {
    let title: String
    let subtitle: String
    let systemImage: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .foregroundStyle(.teal)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

private struct SettingsStatusRow: View {
    let message: String
    let systemImage: String
    let color: Color

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: systemImage)
                .foregroundStyle(color)
                .frame(width: 28)
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 4)
    }
}

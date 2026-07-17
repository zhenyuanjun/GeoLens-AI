import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var navigation: AppNavigation
    @EnvironmentObject private var scanSessionStore: ScanSessionStore

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                PageHeader(
                    title: "Field Mission",
                    subtitle: "Mission control and next actions",
                    systemImage: "mountain.2"
                )

                VStack(spacing: 12) {
                    MissionHero(hasActiveSession: scanSessionStore.hasSession)

                    if let session = scanSessionStore.readySession {
                        Button {
                            navigation.selectedTab = .analysis
                        } label: {
                            ContinueSessionCard(session: session)
                        }
                        .buttonStyle(.plain)

                        Button {
                            navigation.selectedTab = .scan
                        } label: {
                            MissionRow(
                                title: "Open capture workspace",
                                subtitle: "Review or replace the current field photo in Scan",
                                systemImage: "viewfinder"
                            )
                        }
                        .buttonStyle(.plain)
                    } else {
                        Button {
                            navigation.selectedTab = .scan
                        } label: {
                            ScanActionCard()
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    QueueTile(value: activeScanCount, label: "Active scan", color: .teal, systemImage: "viewfinder")
                    QueueTile(value: pendingAnalysisCount, label: "Pending analysis", color: .indigo, systemImage: "sparkles")
                    QueueTile(value: reviewCount, label: "Needs review", color: .purple, systemImage: "checkmark.seal")
                    QueueTile(value: pendingSaveCount, label: "Pending save", color: .orange, systemImage: "tray.and.arrow.down")
                }
                .padding(.horizontal)

                NavigationLink {
                    SettingsView()
                } label: {
                    MissionRow(
                        title: "Field setup",
                        subtitle: "Capture defaults and output settings",
                        systemImage: "slider.horizontal.3"
                    )
                }
                .buttonStyle(.plain)
                .padding(.horizontal)

                SectionBlock(title: "Recent Activity", systemImage: "clock.arrow.circlepath") {
                    recentActivity
                }
                .padding(.horizontal)
            }
            .padding(.bottom, 24)
        }
        .background(Color(.systemGroupedBackground))
    }

    @ViewBuilder
    private var recentActivity: some View {
        if let session = scanSessionStore.readySession {
            ActivityRow(
                title: "Field photo captured",
                subtitle: "\(session.scanType) • \(session.capturedAt.formatted(date: .abbreviated, time: .shortened))",
                systemImage: "camera.viewfinder"
            )

            if let result = session.aiAnalysisResult {
                ActivityRow(
                    title: "Decision support ready",
                    subtitle: result.shouldSave ? "Review the recommendation before saving." : "Review the recommendation before retaking or discarding.",
                    systemImage: "checkmark.seal"
                )
            } else {
                ActivityRow(
                    title: "Analysis pending",
                    subtitle: "The current photo is waiting in Analysis.",
                    systemImage: "sparkles"
                )
            }
        } else {
            ActivityRow(
                title: "Ready for a field scan",
                subtitle: "No active scan or analysis is waiting for review.",
                systemImage: "viewfinder"
            )
        }
    }

    private var activeScanCount: String {
        scanSessionStore.hasSession ? "1" : "0"
    }

    private var pendingAnalysisCount: String {
        guard let session = scanSessionStore.readySession else {
            return "0"
        }
        return session.aiAnalysisResult == nil ? "1" : "0"
    }

    private var reviewCount: String {
        scanSessionStore.readySession?.aiAnalysisResult == nil ? "0" : "1"
    }

    private var pendingSaveCount: String {
        guard let session = scanSessionStore.readySession,
              session.aiAnalysisResult?.shouldSave == true,
              session.linkedSampleDraft.state == .notStarted else {
            return "0"
        }
        return "1"
    }
}

private struct MissionHero: View {
    let hasActiveSession: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Today's field mission")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .textCase(.uppercase)

                    Text(hasActiveSession ? "Continue the current field read" : "Capture evidence, then decide")
                        .font(.title2.bold())
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer()

                Image(systemName: "location.viewfinder")
                    .font(.title2)
                    .foregroundStyle(.teal)
            }

            Text("Use Scan for the field photo and Analysis for decision support. Save only the evidence that matters.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            MissionPill(
                text: hasActiveSession ? "Session in progress" : "Ready to scan",
                systemImage: hasActiveSession ? "circle.fill" : "checkmark.circle"
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct ScanActionCard: View {
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "viewfinder.circle.fill")
                .font(.system(size: 42))
                .foregroundStyle(.teal)

            VStack(alignment: .leading, spacing: 4) {
                Text("Start a Field Scan")
                    .font(.headline)
                    .foregroundStyle(.primary)

                Text("Open the capture workspace")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Image(systemName: "chevron.right.circle")
                .font(.title3)
                .foregroundStyle(.tertiary)
        }
        .padding(16)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct ContinueSessionCard: View {
    let session: ScanSession

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: session.aiAnalysisResult == nil ? "sparkles.rectangle.stack" : "checkmark.seal.fill")
                .font(.system(size: 38))
                .foregroundStyle(.indigo)

            VStack(alignment: .leading, spacing: 4) {
                Text(session.aiAnalysisResult == nil ? "Continue Analysis" : "Review Decision")
                    .font(.headline)
                    .foregroundStyle(.primary)

                Text(session.scanType)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Image(systemName: "chevron.right.circle")
                .font(.title3)
                .foregroundStyle(.tertiary)
        }
        .padding(16)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct QueueTile: View {
    let value: String
    let label: String
    let color: Color
    let systemImage: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(color)

            Text(value)
                .font(.title.bold())

            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct MissionRow: View {
    let title: String
    let subtitle: String
    let systemImage: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(.teal)
                .frame(width: 30)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption.bold())
                .foregroundStyle(.tertiary)
        }
        .padding(16)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct ActivityRow: View {
    let title: String
    let subtitle: String
    let systemImage: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: systemImage)
                .foregroundStyle(.teal)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)
        }
    }
}

private struct MissionPill: View {
    let text: String
    let systemImage: String

    var body: some View {
        Label(text, systemImage: systemImage)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Color(.tertiarySystemBackground), in: Capsule())
    }
}

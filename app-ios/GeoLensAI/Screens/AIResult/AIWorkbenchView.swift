import SwiftUI

struct AIWorkbenchView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @EnvironmentObject private var navigation: AppNavigation
    @EnvironmentObject private var scanSessionStore: ScanSessionStore

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                PageHeader(
                    title: "Analysis",
                    subtitle: "Review the photo, then choose what to do",
                    systemImage: "sparkles"
                )

                VStack(spacing: 12) {
                    workbenchContent
                }
                .padding(.horizontal)
            }
            .padding(.bottom, 24)
        }
        .background(Color(.systemGroupedBackground))
    }

    @ViewBuilder
    private var workbenchContent: some View {
        switch scanSessionStore.status {
        case .empty:
            VStack(spacing: 12) {
                EmptyState(
                    title: "No photo to analyze",
                    message: "Go to Scan and take a photo or choose one from your library.",
                    systemImage: "sparkles.rectangle.stack"
                )

                PrimaryButton(title: "Go to Scan", systemImage: "viewfinder") {
                    navigation.selectedTab = .scan
                }
            }
        case .loading:
            SectionBlock(title: "Photo Analysis", systemImage: "clock") {
                LoadingState(message: "Preparing your photo")
            }
        case .ready:
            if let session = scanSessionStore.readySession {
                SectionBlock(title: "Current Photo", systemImage: "viewfinder") {
                    ActiveScanRow(session: session)
                }

                SectionBlock(title: "Photo Analysis", systemImage: "sparkles.rectangle.stack") {
                    analysisQueueContent(session)
                }
            } else {
                VStack(spacing: 12) {
                    EmptyState(
                        title: "No photo to analyze",
                        message: "Go to Scan and take a photo or choose one from your library.",
                        systemImage: "sparkles.rectangle.stack"
                    )

                    PrimaryButton(title: "Go to Scan", systemImage: "viewfinder") {
                        navigation.selectedTab = .scan
                    }
                }
            }
        case .error(let failure):
            VStack(spacing: 12) {
                EmptyState(
                    title: failure.title,
                    message: failure.displayMessage,
                    systemImage: "exclamationmark.triangle"
                )

                PrimaryButton(title: "Back to Scan", systemImage: "viewfinder") {
                    navigation.selectedTab = .scan
                }
            }
        }
    }

    @ViewBuilder
    private func analysisQueueContent(_ session: ScanSession) -> some View {
        if let result = session.aiAnalysisResult {
            DecisionSupportRow(result: result)

            NavigationLink {
                AIResultView()
            } label: {
                WorkbenchActionLabel(
                    title: "Review Decision",
                    subtitle: "Compare the evidence and choose whether to save, retake, or discard",
                    systemImage: "checkmark.seal"
                )
            }
            .buttonStyle(.plain)
        } else {
            switch scanSessionStore.analysisStatus {
            case .idle:
                InlineWorkbenchState(
                    title: "Ready to analyze",
                    message: "Start analysis to review visible features and get a suggested next step.",
                    systemImage: "clock"
                )

                NavigationLink {
                    AIResultView()
                } label: {
                    WorkbenchActionLabel(
                        title: "Run Analysis",
                        subtitle: "Review visible features and prepare a recommendation",
                        systemImage: "sparkles"
                    )
                }
                .buttonStyle(.plain)
            case .analyzing:
                LoadingState(message: "Analysis in progress")
            case .ready(let result):
                DecisionSupportRow(result: result)

                NavigationLink {
                    AIResultView()
                } label: {
                    WorkbenchActionLabel(
                        title: "Review Decision",
                        subtitle: "Compare the evidence and choose the next step",
                        systemImage: "checkmark.seal"
                    )
                }
                .buttonStyle(.plain)
            case .failed(let failure):
                InlineWorkbenchState(
                    title: failure.title,
                    message: failure.displayMessage,
                    systemImage: "exclamationmark.triangle"
                )

                if failure.kind == .quotaExceeded {
                    PrimaryButton(title: "View Plan", systemImage: "person.crop.circle") {
                        navigation.selectedTab = .account
                    }

                    Button {
                        navigation.selectedTab = .scan
                    } label: {
                        Text("Cancel")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                } else {
                    PrimaryButton(title: failure.primaryActionTitle, systemImage: "arrow.clockwise") {
                        Task {
                            await scanSessionStore.analyzeCurrentSession(
                                using: environment.makeAIAnalyzer(),
                                fieldObservationStore: environment.fieldObservationStore
                            )
                        }
                    }

                    Button {
                        navigation.selectedTab = .scan
                    } label: {
                        Label("Back to Scan", systemImage: "viewfinder")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
    }
}

private struct WorkbenchActionLabel: View {
    let title: String
    let subtitle: String
    let systemImage: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(.indigo)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

            Image(systemName: "chevron.right")
                .font(.caption.bold())
                .foregroundStyle(.tertiary)
        }
        .padding(12)
        .background(Color.indigo.opacity(0.08), in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
    }
}

private struct DecisionSupportRow: View {
    let result: AIAnalysisResult

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Analysis complete", systemImage: "checkmark.seal.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(result.shouldSave ? .teal : .orange)

                Spacer()

                Text("\(Int(result.confidence * 100))%")
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            Text(result.summary)
                .font(.subheadline)

            Text(result.recommendation)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct ActiveScanRow: View {
    let session: ScanSession

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "camera.viewfinder")
                .foregroundStyle(.teal)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 4) {
                Text(session.scanType)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Text(session.capturedAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Text(session.source)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Text(session.aiAnalysisResult == nil ? "Not analyzed" : "Ready")
                .font(.caption.weight(.semibold))
                .foregroundStyle(session.aiAnalysisResult == nil ? .indigo : .teal)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background((session.aiAnalysisResult == nil ? Color.indigo : Color.teal).opacity(0.12), in: Capsule())
        }
    }
}

private struct InlineWorkbenchState: View {
    let title: String
    let message: String
    let systemImage: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: systemImage)
                .foregroundStyle(.secondary)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
    }
}

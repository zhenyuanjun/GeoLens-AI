import SwiftUI

struct AIWorkbenchView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @EnvironmentObject private var scanSessionStore: ScanSessionStore

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                PageHeader(
                    title: "Analysis",
                    subtitle: "Analyze → Decide → Save",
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
            EmptyState(
                title: "No scan to analyze",
                message: "Analysis begins after a field photo is created in Scan. The active session will appear here automatically.",
                systemImage: "sparkles.rectangle.stack"
            )
        case .loading:
            SectionBlock(title: "Analysis Queue", systemImage: "clock") {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Preparing the active scan session")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
            }
        case .ready:
            if let session = scanSessionStore.readySession {
                SectionBlock(title: "Active Scan Session", systemImage: "viewfinder") {
                    ActiveScanRow(session: session)
                }

                SectionBlock(title: "Analysis Queue", systemImage: "sparkles.rectangle.stack") {
                    analysisQueueContent(session)
                }
            } else {
                EmptyState(
                    title: "No scan to analyze",
                    message: "Create a field photo in Scan. It will appear here when it is ready for analysis.",
                    systemImage: "sparkles.rectangle.stack"
                )
            }
        case .error(let message):
            EmptyState(
                title: "Scan session unavailable",
                message: "\(message) Return to Scan when you are ready to replace the field photo.",
                systemImage: "exclamationmark.triangle"
            )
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
                    title: "Pending analysis",
                    message: "This captured photo is ready for field decision support.",
                    systemImage: "clock"
                )

                NavigationLink {
                    AIResultView()
                } label: {
                    WorkbenchActionLabel(
                        title: "Run Analysis",
                        subtitle: "Check the active photo and prepare it for human review",
                        systemImage: "sparkles"
                    )
                }
                .buttonStyle(.plain)
            case .analyzing:
                HStack(spacing: 10) {
                    ProgressView()
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Analysis in progress")
                            .font(.subheadline.weight(.semibold))
                        Text("Reviewing visible field evidence")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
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
            case .failed(let message):
                InlineWorkbenchState(
                    title: "Analysis needs attention",
                    message: message,
                    systemImage: "exclamationmark.triangle"
                )

                PrimaryButton(title: "Retry Analysis", systemImage: "arrow.clockwise") {
                    Task {
                        await scanSessionStore.analyzeCurrentSession(
                            using: environment.makeAIAnalyzer(),
                            fieldObservationStore: environment.fieldObservationStore
                        )
                    }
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
        .background(Color.indigo.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
    }
}

private struct DecisionSupportRow: View {
    let result: AIAnalysisResult

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Ready for review", systemImage: "checkmark.seal.fill")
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

            Text(session.aiAnalysisResult == nil ? "Pending" : "Ready")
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

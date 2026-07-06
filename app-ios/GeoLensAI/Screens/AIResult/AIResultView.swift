import SwiftUI

struct AIResultView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @EnvironmentObject private var scanSessionStore: ScanSessionStore
    @StateObject private var viewModel: AIResultViewModel

    let sample: SamplePreview

    init(sample: SamplePreview) {
        self.sample = sample
        _viewModel = StateObject(wrappedValue: AIResultViewModel(sampleID: sample.id))
    }

    var body: some View {
        let activeSession = scanSessionStore.readySession
        let result = viewModel.latestResult
        let displaySample = displaySample(result: result)
        let fieldReadSummary = activeSession?.aiFieldReadSummary ?? result?.textureDescription ?? displaySample.texture
        let suggestedMinerals = activeSession?.suggestedMinerals ?? displaySample.minerals
        let recommendation = activeSession?.recommendedNextStep ?? result?.recommendation ?? displaySample.recommendation

        ScrollView {
            VStack(spacing: 16) {
                PageHeader(
                    title: "AI Field Read",
                    subtitle: activeSession == nil ? "Decision support • Sample \(displaySample.sampleNumber)" : "Decision support • Active scan",
                    systemImage: "sparkles"
                )

                statusBanner

                VStack(spacing: 12) {
                    if let activeSession {
                        SectionBlock(title: "Scan Session", systemImage: "viewfinder") {
                            ResultDetailRow(label: "Scan ID", value: String(activeSession.scanID.uuidString.prefix(8)))
                            ResultDetailRow(label: "Type", value: activeSession.scanType)
                            ResultDetailRow(label: "Source", value: activeSession.source)
                            ResultDetailRow(label: "Draft", value: activeSession.linkedSampleDraft.state.rawValue)
                        }
                    }

                    SectionBlock(title: "Likely Minerals", systemImage: "square.stack.3d.up") {
                        mineralsContent(suggestedMinerals)
                    }

                    SectionBlock(title: "Field Read Summary", systemImage: "scribble.variable") {
                        Text(fieldReadSummary)
                            .font(.body)
                            .foregroundStyle(.secondary)
                    }

                    SectionBlock(title: "Grain Size", systemImage: "circle.grid.3x3") {
                        Text(result?.grainSizeBand ?? displaySample.grainSize)
                            .font(.body)
                    }

                    SectionBlock(title: "Recommendation", systemImage: "arrow.triangle.branch") {
                        Text(recommendation)
                            .font(.body)
                            .foregroundStyle(.secondary)
                    }

                    SectionBlock(title: "Decision Support", systemImage: "exclamationmark.shield") {
                        if let activeSession {
                            ResultDetailRow(label: "Confidence", value: "\(Int(activeSession.confidence * 100))%")
                            ResultDetailRow(label: "Photo type", value: activeSession.photoType)
                            DetailText(activeSession.temporaryNotes)
                        } else if let result {
                            ResultDetailRow(label: "Model", value: "\(result.modelName) \(result.modelVersion)")
                            ResultDetailRow(label: "Confidence", value: confidenceText(result.confidenceScore))

                            if let economicPotential = result.economicPotential {
                                ResultDetailRow(label: "Potential", value: economicPotential.capitalized)
                            }

                            if let evidenceNotes = result.evidenceNotes {
                                DetailText(evidenceNotes)
                            }
                        }

                        DetailText("AI output supports field screening and documentation. Lab verification remains the source for assay decisions.")
                    }

                    SectionBlock(title: "Next Step", systemImage: "arrow.triangle.branch") {
                        NavigationLink {
                            NewSampleView()
                        } label: {
                            ResultActionRow(
                                title: "Save as sample",
                                subtitle: activeSession?.linkedSampleDraft.sampleNumber ?? "Create a durable sample record after review",
                                systemImage: "tray.and.arrow.down"
                            )
                        }
                        .buttonStyle(.plain)

                        NavigationLink {
                            ReportPreviewView(sample: displaySample)
                        } label: {
                            ResultActionRow(
                                title: "Open field summary",
                                subtitle: "Preview report metadata and export flow",
                                systemImage: "doc.richtext"
                            )
                        }
                        .buttonStyle(.plain)

                        if activeSession != nil {
                            Button(role: .cancel) {
                                scanSessionStore.cancelSession()
                            } label: {
                                ResultActionRow(
                                    title: "Cancel scan session",
                                    subtitle: "Clear the transient field read",
                                    systemImage: "xmark.circle"
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal)
            }
            .padding(.bottom, 24)
        }
        .background(Color(.systemGroupedBackground))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await loadIfNeeded()
        }
        .refreshable {
            await viewModel.load(repository: environment.repository)
        }
    }

    @ViewBuilder
    private var statusBanner: some View {
        if scanSessionStore.hasSession {
            scanSessionStatusBanner
        } else {
            repositoryStatusBanner
        }
    }

    @ViewBuilder
    private var repositoryStatusBanner: some View {
        switch viewModel.state {
        case .idle:
            EmptyView()
        case .loading:
            HStack(spacing: 10) {
                ProgressView()
                Text("Loading AI result")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal)
        case .loaded:
            EmptyView()
        case .empty:
            InlineResultState(
                title: "No AI result",
                message: "This sample does not have an AI analysis result yet.",
                systemImage: "sparkles"
            )
            .padding(.horizontal)
        case .failed(let message):
            VStack(alignment: .leading, spacing: 10) {
                Label("Could not load AI result", systemImage: "exclamationmark.triangle")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.orange)

                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                PrimaryButton(title: "Retry", systemImage: "arrow.clockwise") {
                    Task {
                        await viewModel.load(repository: environment.repository)
                    }
                }
            }
            .padding(.horizontal)
        }
    }

    @ViewBuilder
    private var scanSessionStatusBanner: some View {
        switch scanSessionStore.status {
        case .empty:
            EmptyView()
        case .loading:
            HStack(spacing: 10) {
                ProgressView()
                Text("Preparing scan field read")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal)
        case .ready:
            InlineResultState(
                title: "Active scan session",
                message: "This AI field read is using the transient scan result.",
                systemImage: "checkmark.seal"
            )
            .padding(.horizontal)
        case .error(let message):
            VStack(alignment: .leading, spacing: 10) {
                InlineResultState(
                    title: "Scan session error",
                    message: message,
                    systemImage: "exclamationmark.triangle"
                )

                PrimaryButton(title: "Retry scan", systemImage: "arrow.clockwise") {
                    Task {
                        await scanSessionStore.retryMockScan()
                    }
                }
            }
            .padding(.horizontal)
        }
    }

    @ViewBuilder
    private func mineralsContent(_ minerals: [MineralPrediction]) -> some View {
        if minerals.isEmpty {
            InlineResultState(
                title: "No mineral predictions",
                message: "Mineral predictions will appear after an AI analysis is available.",
                systemImage: "square.stack.3d.up"
            )
        } else {
            ForEach(minerals) { mineral in
                MineralRow(mineral: mineral)
            }
        }
    }

    private func loadIfNeeded() async {
        if scanSessionStore.hasSession {
            return
        }

        if case .idle = viewModel.state {
            await viewModel.load(repository: environment.repository)
        }
    }

    private func displaySample(result: AIResultDTO?) -> SamplePreview {
        guard let result else {
            return sample
        }

        return sample.applying(aiResult: result)
    }

    private func confidenceText(_ value: Decimal?) -> String {
        guard let value else {
            return "Not available"
        }

        let percent = NSDecimalNumber(decimal: value).doubleValue * 100
        return "\(Int(percent.rounded()))%"
    }
}

private struct MineralRow: View {
    let mineral: MineralPrediction

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(mineral.name)
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(Int(mineral.confidence * 100))%")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            ProgressView(value: mineral.confidence)
                .tint(progressColor)
        }
    }

    private var progressColor: Color {
        mineral.confidence >= 0.75 ? .teal : .orange
    }
}

private struct DetailText: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(.secondary)
    }
}

private struct ResultDetailRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .top) {
            Text(label)
                .foregroundStyle(.secondary)
                .frame(width: 84, alignment: .leading)

            Text(value)
                .fontWeight(.medium)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.subheadline)
    }
}

private struct InlineResultState: View {
    let title: String
    let message: String
    let systemImage: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline.weight(.semibold))

                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)
        }
    }
}

private struct ResultActionRow: View {
    let title: String
    let subtitle: String
    let systemImage: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage)
                .foregroundStyle(.teal)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption.bold())
                .foregroundStyle(.tertiary)
        }
    }
}

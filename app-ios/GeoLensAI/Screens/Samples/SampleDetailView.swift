import SwiftUI

struct SampleDetailView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @StateObject private var viewModel: SampleDetailViewModel

    let sample: SamplePreview
    let showsSavedConfirmation: Bool

    init(sample: SamplePreview, showsSavedConfirmation: Bool = false) {
        self.sample = sample
        self.showsSavedConfirmation = showsSavedConfirmation
        _viewModel = StateObject(wrappedValue: SampleDetailViewModel(initialSample: sample))
    }

    var body: some View {
        let detail = viewModel.detail
        let displaySample = detail.sample

        ScrollView {
            VStack(spacing: 16) {
                PageHeader(
                    title: "Saved Sample \(displaySample.sampleNumber)",
                    subtitle: "Created from field scan • \(displaySample.status)",
                    systemImage: "tray.full"
                )

                if showsSavedConfirmation {
                    savedConfirmationBanner(displaySample)
                }

                statusBanner

                VStack(spacing: 12) {
                    SectionBlock(title: "Scan Context", systemImage: "viewfinder") {
                        DetailRow(label: "Origin", value: "Rock / microscope scan")
                        DetailRow(label: "Decision", value: displaySample.recommendation)
                        DetailRow(label: "Potential", value: displaySample.economicPotential)
                    }

                    SectionBlock(title: "Overview", systemImage: "list.bullet.rectangle") {
                        DetailRow(label: "Project", value: displaySample.project)
                        DetailRow(label: "Mine", value: displaySample.mineName)
                        DetailRow(label: "Collector", value: displaySample.collector)
                        DetailRow(label: "Type", value: displaySample.sampleType)
                        DetailRow(label: "Location", value: displaySample.location)
                        Text(displaySample.notes)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    SectionBlock(title: "Photos", systemImage: "photo.on.rectangle") {
                        photosContent(detail.photos)
                    }

                    SectionBlock(title: "Observation", systemImage: "eye") {
                        observationContent(detail.observation)
                    }

                    SectionBlock(title: "AI Field Read", systemImage: "sparkles") {
                        aiResultContent(detail)
                    }

                    SectionBlock(title: "Lab Result", systemImage: "testtube.2") {
                        labResultContent(detail.labResults)
                    }

                    SectionBlock(title: "Field Summary", systemImage: "doc.richtext") {
                        reportContent(detail)
                    }
                }
                .padding(.horizontal)
            }
            .padding(.bottom, 24)
        }
        .background(Color(.systemGroupedBackground))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await loadDetailIfNeeded()
        }
        .refreshable {
            await viewModel.load(
                repository: environment.repository,
                observationStore: environment.fieldObservationStore
            )
        }
    }

    private func savedConfirmationBanner(_ sample: SamplePreview) -> some View {
        SectionBlock(title: "Sample Saved", systemImage: "checkmark.seal.fill") {
            Text("\(sample.sampleNumber) was saved successfully.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            NavigationLink {
                SamplesListView()
            } label: {
                Label("Back to Samples", systemImage: "list.bullet")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.bordered)
            .tint(.teal)
        }
        .padding(.horizontal)
    }

    @ViewBuilder
    private var statusBanner: some View {
        switch viewModel.state {
        case .idle:
            EmptyView()
        case .loading:
            HStack(spacing: 10) {
                ProgressView()

                Text("Loading sample detail")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Spacer()
            }
            .padding(.horizontal)
        case .loaded:
            EmptyView()
        case .empty:
            EmptyView()
        case .failed(let message):
            VStack(alignment: .leading, spacing: 10) {
                Label("Could not load latest detail", systemImage: "exclamationmark.triangle")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.orange)

                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                PrimaryButton(title: "Retry", systemImage: "arrow.clockwise") {
                    Task {
                        await viewModel.load(
                            repository: environment.repository,
                            observationStore: environment.fieldObservationStore
                        )
                    }
                }
            }
            .padding(.horizontal)
        }
    }

    @ViewBuilder
    private func photosContent(_ photos: [SamplePhotoDTO]) -> some View {
        if photos.isEmpty {
            InlineEmptyState(
                title: "No photos",
                message: "Photos will appear here once they are attached to this sample.",
                systemImage: "photo"
            )
        } else {
            HStack(spacing: 10) {
                ForEach(Array(photos.prefix(3))) { photo in
                    PhotoPlaceholder(
                        label: photo.photoType.capitalized,
                        detail: photo.magnification ?? photo.lightingType ?? photo.captureDevice
                    )
                }
            }
        }
    }

    @ViewBuilder
    private func observationContent(_ observation: FieldObservation?) -> some View {
        if let observation {
            DetailRow(label: "Surface", value: surfaceSummary(observation))
            DetailRow(label: "Texture", value: observation.texture ?? "Not recorded")
            DetailRow(label: "Particles", value: boolText(observation.reflectiveParticles))
            DetailRow(label: "AI Summary", value: observation.aiSummary ?? "Not available")
            DetailRow(label: "Action", value: observation.recommendedAction ?? "Not available")
        } else {
            InlineEmptyState(
                title: "No observation",
                message: "Field observations are stored locally after capture.",
                systemImage: "eye"
            )
        }
    }

    @ViewBuilder
    private func aiResultContent(_ detail: SampleDetailData) -> some View {
        if let aiResult = detail.aiResults.first {
            Text(aiResult.textureDescription ?? detail.sample.texture)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            DetailRow(label: "Grain size", value: aiResult.grainSizeBand ?? detail.sample.grainSize)
            DetailRow(label: "Confidence", value: confidenceText(aiResult.confidenceScore))

            if let evidenceNotes = aiResult.evidenceNotes {
                DetailRow(label: "Evidence", value: evidenceNotes)
            }

            NavigationLink {
                AIResultView(sample: detail.sample)
            } label: {
                Label("Open AI field read", systemImage: "chevron.right.circle")
                    .font(.subheadline.weight(.semibold))
            }
        } else {
            InlineEmptyState(
                title: "No AI results",
                message: "Run analysis later to add decision-support results.",
                systemImage: "sparkles"
            )

            NavigationLink {
                AIResultView(sample: detail.sample)
            } label: {
                Label("Open AI field read placeholder", systemImage: "chevron.right.circle")
                    .font(.subheadline.weight(.semibold))
            }
        }
    }

    @ViewBuilder
    private func labResultContent(_ labResults: [LabResultDTO]) -> some View {
        if let labResult = labResults.first {
            DetailRow(label: "Test type", value: labResult.testType)
            DetailRow(label: "Status", value: labResult.qaStatus.capitalized)

            if let labName = labResult.labName {
                DetailRow(label: "Lab", value: labName)
            }

            if let reportURL = labResult.reportURL {
                DetailRow(label: "Reference", value: reportURL)
            }
        } else {
            InlineEmptyState(
                title: "No lab results",
                message: "Assay or verification data will appear here when available.",
                systemImage: "testtube.2"
            )
        }
    }

    @ViewBuilder
    private func reportContent(_ detail: SampleDetailData) -> some View {
        if let report = detail.reports.first {
            DetailRow(label: "Report type", value: report.reportType)
            DetailRow(label: "URL", value: report.reportURL)
        } else {
            InlineEmptyState(
                title: "No reports",
                message: "Field summary metadata will appear here after a report is generated.",
                systemImage: "doc.richtext"
            )
        }

        NavigationLink {
            ReportPreviewView(sample: detail.sample)
        } label: {
            Label("Open field summary", systemImage: "chevron.right.circle")
                .font(.subheadline.weight(.semibold))
        }
    }

    private func loadDetailIfNeeded() async {
        if case .idle = viewModel.state {
            await viewModel.load(
                repository: environment.repository,
                observationStore: environment.fieldObservationStore
            )
        }
    }

    private func surfaceSummary(_ observation: FieldObservation) -> String {
        let values = [
            observation.weatheringLevel,
            observation.moisture,
            observation.surfaceCondition
        ]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        return values.isEmpty ? "Not recorded" : values.joined(separator: " • ")
    }

    private func boolText(_ value: Bool?) -> String {
        guard let value else {
            return "Not recorded"
        }

        return value ? "Visible" : "Not visible"
    }

    private func confidenceText(_ value: Decimal?) -> String {
        guard let value else {
            return "Not available"
        }

        let percent = NSDecimalNumber(decimal: value).doubleValue * 100
        return "\(Int(percent.rounded()))%"
    }
}

private struct DetailRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .top) {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(width: 88, alignment: .leading)

            Text(value)
                .font(.subheadline)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct PhotoPlaceholder: View {
    let label: String
    let detail: String?

    init(label: String, detail: String? = nil) {
        self.label = label
        self.detail = detail
    }

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "photo")
                .font(.title3)
                .foregroundStyle(.secondary)

            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)

            if let detail {
                Text(detail)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 88)
        .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
    }
}

private struct InlineEmptyState: View {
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

import SwiftUI

struct SampleDetailView: View {
    @Environment(\.dismiss) private var dismiss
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
                RepresentativeImageView(
                    image: displaySample.representativeImage,
                    height: 248,
                    cornerRadius: 14
                )
                .padding(.horizontal)

                PageHeader(
                    title: "Saved Sample \(displaySample.sampleNumber)",
                    subtitle: "\(displaySample.project) • \(displaySample.status)",
                    systemImage: "tray.full"
                )

                if showsSavedConfirmation {
                    savedConfirmationBanner(displaySample)
                }

                statusBanner

                VStack(spacing: 12) {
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

                    SectionBlock(title: "Field Observations", systemImage: "eye") {
                        observationContent(detail.observation)
                    }

                    SectionBlock(title: "AI Analysis", systemImage: "sparkles") {
                        aiResultContent(detail)
                    }

                    if detail.photos.count > 1 {
                        SectionBlock(title: "Additional Photos", systemImage: "photo.on.rectangle") {
                            photosContent(Array(detail.photos.dropFirst()))
                        }
                    }

                    SectionBlock(title: "Decision Summary", systemImage: "viewfinder") {
                        DetailRow(label: "Origin", value: "Rock / microscope scan")
                        DetailRow(label: "Decision", value: displaySample.recommendation)
                        DetailRow(label: "Potential", value: displaySample.economicPotential)
                    }

                    SectionBlock(title: "Lab Result", systemImage: "testtube.2") {
                        labResultContent(detail.labResults)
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

            Button {
                dismiss()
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
        case .failed(let failure):
            VStack(alignment: .leading, spacing: 10) {
                Label(failure.title, systemImage: "exclamationmark.triangle")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.orange)

                Text(failure.displayMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                PrimaryButton(title: "Try Again", systemImage: "arrow.clockwise") {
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
        HStack(spacing: 10) {
            ForEach(Array(photos.prefix(3))) { photo in
                VStack(alignment: .leading, spacing: 4) {
                    RepresentativeImageView(
                        image: RepresentativeImage(photo: photo),
                        height: 88,
                        preferThumbnail: true,
                        cornerRadius: 10
                    )

                    Text(photo.photoType.capitalized)
                        .font(.caption2.weight(.semibold))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    @ViewBuilder
    private func observationContent(_ observation: FieldObservation?) -> some View {
        if let observation {
            DetailRow(label: "Surface", value: surfaceSummary(observation))
            DetailRow(label: "Texture", value: observation.texture ?? "Not recorded")
            DetailRow(label: "Grain size", value: observation.grainSize ?? observation.grainVisibility ?? "Not recorded")
            DetailRow(label: "Color", value: observation.dominantColors.isEmpty ? "Not recorded" : observation.dominantColors.joined(separator: ", "))
            DetailRow(label: "Particles", value: boolText(observation.reflectiveParticles))
            DetailRow(label: "Veins", value: boolText(observation.veinsVisible))
            DetailRow(label: "Fractures", value: boolText(observation.fracturesVisible))
            DetailRow(label: "Boundaries", value: boolText(observation.crystalBoundariesVisible))

            if !observation.humanNotes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                DetailRow(label: "Field notes", value: observation.humanNotes)
            }
        } else {
            InlineEmptyState(
                title: "No observations saved",
                message: "This sample does not have saved field observations.",
                systemImage: "eye"
            )
        }
    }

    @ViewBuilder
    private func aiResultContent(_ detail: SampleDetailData) -> some View {
        if let aiResult = detail.aiResults.first {
            Text(aiResult.summary ?? aiResult.textureDescription ?? detail.sample.texture)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            DetailRow(label: "Grain size", value: aiResult.grainSizeBand ?? detail.sample.grainSize)
            DetailRow(label: "Confidence", value: confidenceText(aiResult.confidenceScore))

            if let evidenceNotes = aiResult.evidenceNotes {
                DetailRow(label: "Evidence", value: evidenceNotes)
            }
        } else {
            InlineEmptyState(
                title: "No analysis saved",
                message: "This sample was saved without an AI analysis.",
                systemImage: "sparkles"
            )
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
                message: "No lab results have been added. Use the AI findings as preliminary guidance only.",
                systemImage: "testtube.2"
            )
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

import SwiftUI
import UIKit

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
                    SamplePhotoPreview(
                        imageURL: resolvedImageURL(for: photo),
                        label: photo.photoType.capitalized,
                        detail: photo.magnification ?? photo.lightingType ?? photo.captureDevice
                    )
                }
            }
        }
    }

    private func resolvedImageURL(for photo: SamplePhotoDTO) -> URL? {
        let reference = [photo.thumbnailURL, photo.imageURL]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first(where: { !$0.isEmpty })

        guard let reference,
              let url = URL(string: reference) else {
            return nil
        }

        if url.scheme != nil {
            return url
        }

        return URL(string: reference, relativeTo: environment.configuration.backendBaseURL)?.absoluteURL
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
                message: "Field observations appear here after a captured analysis is saved.",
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
                title: "No AI results",
                message: "No decision-support result was saved with this sample.",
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
                message: "Assay or verification data will appear here when available.",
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

private struct SamplePhotoPreview: View {
    let imageURL: URL?
    let label: String
    let detail: String?

    init(imageURL: URL?, label: String, detail: String? = nil) {
        self.imageURL = imageURL
        self.label = label
        self.detail = detail
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            imageContent

            LinearGradient(
                colors: [.clear, .black.opacity(0.72)],
                startPoint: .center,
                endPoint: .bottom
            )

            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)

                if let detail {
                    Text(detail)
                        .font(.caption2)
                        .lineLimit(1)
                }
            }
            .foregroundStyle(.white)
            .padding(8)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 88)
        .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label) sample photo")
        .accessibilityValue(detail ?? "")
    }

    @ViewBuilder
    private var imageContent: some View {
        if let imageURL, imageURL.isFileURL {
            if let image = UIImage(contentsOfFile: imageURL.path) {
                previewImage(Image(uiImage: image))
            } else {
                unavailableImage
            }
        } else if let imageURL,
                  let scheme = imageURL.scheme?.lowercased(),
                  scheme == "http" || scheme == "https" {
            AsyncImage(url: imageURL) { phase in
                switch phase {
                case .empty:
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                case .success(let image):
                    previewImage(image)
                case .failure:
                    unavailableImage
                @unknown default:
                    unavailableImage
                }
            }
        } else {
            unavailableImage
        }
    }

    private func previewImage(_ image: Image) -> some View {
        image
            .resizable()
            .scaledToFill()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
    }

    private var unavailableImage: some View {
        VStack(spacing: 4) {
            Image(systemName: "photo.badge.exclamationmark")
                .font(.title3)

            Text("Image unavailable")
                .font(.caption2)
        }
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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

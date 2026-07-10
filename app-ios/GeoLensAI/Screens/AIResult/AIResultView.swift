import SwiftUI
import UIKit

struct AIResultView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @EnvironmentObject private var scanSessionStore: ScanSessionStore

    let sample: SamplePreview
    @State private var navigateToCapture = false
    @State private var didDiscardPhoto = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                PageHeader(
                    title: "AI Validation",
                    subtitle: "Human notes against AI field read",
                    systemImage: "sparkles"
                )

                VStack(spacing: 12) {
                    analysisContent
                }
                .padding(.horizontal)
            }
            .padding(.bottom, 24)
        }
        .background(Color(.systemGroupedBackground))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await analyzeIfNeeded()
        }
        .navigationDestination(isPresented: $navigateToCapture) {
            CaptureView(sample: sample)
        }
    }

    @ViewBuilder
    private var analysisContent: some View {
        if didDiscardPhoto {
            discardCompletionSection
        } else if let session = scanSessionStore.readySession {
            scanSummary(session)

            switch scanSessionStore.analysisStatus {
            case .idle, .analyzing:
                SectionBlock(title: "Checking Photo", systemImage: "sparkles") {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Reviewing the captured frame")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }

                    Text("Use this decision as field support. Lab verification remains the source for final assay decisions.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            case .ready(let result):
                validationSection(session, result: result)
                nextStepSection(result)
            case .failed(let message):
                SectionBlock(title: "Analysis Issue", systemImage: "exclamationmark.triangle") {
                    DecisionBadge(
                        title: "Could not analyze",
                        message: message,
                        systemImage: "exclamationmark.triangle",
                        tint: .orange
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
        } else {
            SectionBlock(title: "No Photo", systemImage: "viewfinder") {
                DecisionBadge(
                    title: "Capture first",
                    message: "Take a photo before running the local AI decision check.",
                    systemImage: "camera.viewfinder",
                    tint: .secondary
                )

                NavigationLink {
                    CaptureView(sample: sample)
                } label: {
                    PrimaryActionLabel(title: "Capture Photo", systemImage: "camera.viewfinder")
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private func scanSummary(_ session: ScanSession) -> some View {
        SectionBlock(title: "Current Photo", systemImage: "camera.viewfinder") {
            if let storedImage = session.storedImage {
                StoredPhotoPreview(storedImage: storedImage)
            }

            CompactResultRow(label: "Mode", value: session.captureMetadata.captureMode.title)
            if let magnification = session.captureMetadata.magnification {
                CompactResultRow(label: "Magnification", value: magnification)
            }
            CompactResultRow(label: "Captured", value: session.capturedAt.formatted(date: .abbreviated, time: .shortened))
            CompactResultRow(label: "Orientation", value: session.captureMetadata.orientation)
        }
    }

    @ViewBuilder
    private func validationSection(_ session: ScanSession, result: AIAnalysisResult) -> some View {
        SectionBlock(title: "Validation", systemImage: "rectangle.split.2x1") {
            HumanAIComparisonView(
                humanObservation: session.fieldObservation,
                aiObservation: result.fieldObservation,
                result: result
            )

            Divider()

            ValidationMetrics(result: result)

            DecisionBadge(
                title: result.shouldSave ? "Keep sample" : "Insufficient evidence",
                message: result.summary,
                systemImage: result.shouldSave ? "tray.and.arrow.down" : "camera.viewfinder",
                tint: result.shouldSave ? .teal : .orange
            )
        }
    }

    @ViewBuilder
    private func nextStepSection(_ result: AIAnalysisResult) -> some View {
        SectionBlock(title: "Decision", systemImage: "arrow.forward.circle") {
            if result.shouldSave {
                NavigationLink {
                    NewSampleView()
                } label: {
                    PrimaryActionLabel(title: "Keep Sample", systemImage: "tray.and.arrow.down")
                }
                .buttonStyle(.plain)

                Button {
                    retakePhoto()
                } label: {
                    SecondaryActionLabel(title: "Retake", systemImage: "camera.viewfinder")
                }
                .buttonStyle(.plain)

                Button(role: .destructive) {
                    discardPhoto()
                } label: {
                    DestructiveActionLabel(title: "Discard", systemImage: "trash")
                }
                .buttonStyle(.plain)
            } else {
                Button {
                    retakePhoto()
                } label: {
                    PrimaryActionLabel(title: "Retake", systemImage: "camera.viewfinder")
                }
                .buttonStyle(.plain)

                NavigationLink {
                    NewSampleView()
                } label: {
                    SecondaryActionLabel(title: "Keep Sample", systemImage: "tray.and.arrow.down")
                }
                .buttonStyle(.plain)

                Button(role: .destructive) {
                    discardPhoto()
                } label: {
                    DestructiveActionLabel(title: "Discard", systemImage: "trash")
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var discardCompletionSection: some View {
        SectionBlock(title: "Photo Discarded", systemImage: "checkmark.circle") {
            DecisionBadge(
                title: "Photo discarded",
                message: "The active scan was cleared. Capture a new photo or return to saved samples.",
                systemImage: "trash",
                tint: .secondary
            )

            Button {
                retakePhoto()
            } label: {
                PrimaryActionLabel(title: "Capture New Photo", systemImage: "camera.viewfinder")
            }
            .buttonStyle(.plain)

            NavigationLink {
                SamplesListView()
            } label: {
                SecondaryActionLabel(title: "Back to Samples", systemImage: "list.bullet")
            }
            .buttonStyle(.plain)
        }
    }

    private func analyzeIfNeeded() async {
        guard let session = scanSessionStore.readySession else {
            return
        }

        didDiscardPhoto = false

        guard session.aiAnalysisResult == nil else {
            scanSessionStore.syncAnalysisStatusFromCurrentSession()
            return
        }

        await scanSessionStore.analyzeCurrentSession(
            using: environment.makeAIAnalyzer(),
            fieldObservationStore: environment.fieldObservationStore
        )
    }

    private func retakePhoto() {
        didDiscardPhoto = false
        scanSessionStore.cancelSession()
        navigateToCapture = true
    }

    private func discardPhoto() {
        scanSessionStore.cancelSession()
        didDiscardPhoto = true
    }
}

private struct StoredPhotoPreview: View {
    let storedImage: StoredCapturedImage

    var body: some View {
        Group {
            if let image = UIImage(contentsOfFile: storedImage.localURL.path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    Color.black.opacity(0.88)
                    Image(systemName: "photo")
                        .font(.title2)
                        .foregroundStyle(.white.opacity(0.8))
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 220)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(alignment: .bottomLeading) {
            Text(storedImage.source)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(.black.opacity(0.56), in: Capsule())
                .foregroundStyle(.white)
                .padding(10)
        }
    }
}

private struct HumanAIComparisonView: View {
    let humanObservation: FieldObservation?
    let aiObservation: FieldObservation?
    let result: AIAnalysisResult

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 10) {
                humanPanel
                Divider()
                aiPanel
            }

            VStack(spacing: 10) {
                humanPanel
                Divider()
                aiPanel
            }
        }
    }

    private var humanPanel: some View {
        ObservationComparisonPanel(
            title: "Human",
            systemImage: "person",
            primaryText: humanNotes,
            details: humanDetails,
            tint: .secondary
        )
    }

    private var aiPanel: some View {
        ObservationComparisonPanel(
            title: "AI",
            systemImage: "sparkles",
            primaryText: result.summary,
            details: aiDetails,
            tint: result.shouldSave ? .teal : .orange
        )
    }

    private var humanNotes: String {
        guard let notes = humanObservation?.humanNotes.trimmingCharacters(in: .whitespacesAndNewlines),
              !notes.isEmpty else {
            return "No human notes entered."
        }

        return notes
    }

    private var humanDetails: [ObservationDetail] {
        guard let observation = humanObservation else {
            return []
        }

        return [
            ObservationDetail(label: "Mode", value: observation.captureMode.title)
        ]
    }

    private var aiDetails: [ObservationDetail] {
        guard let observation = aiObservation else {
            return [
                ObservationDetail(label: "Reasoning", value: result.reason)
            ]
        }

        var details: [ObservationDetail] = []
        details.appendIfPresent(label: "Texture", value: observation.texture)
        details.appendIfPresent(label: "Grain visibility", value: observation.grainVisibility)
        details.appendIfPresent(label: "Grain size", value: observation.grainSize)

        if !observation.dominantColors.isEmpty {
            details.append(ObservationDetail(label: "Colors", value: observation.dominantColors.joined(separator: ", ")))
        }

        details.appendIfPresent(label: "Reflective grains", value: observation.reflectiveParticles.fieldValue)
        details.appendIfPresent(label: "Fractures", value: observation.fracturesVisible.fieldValue)
        details.appendIfPresent(label: "Crystal boundaries", value: observation.crystalBoundariesVisible.fieldValue)
        details.appendIfPresent(label: "Veins", value: observation.veinsVisible.fieldValue)

        if details.isEmpty {
            details.append(ObservationDetail(label: "Reasoning", value: result.reason))
        }

        return details
    }
}

private struct ObservationComparisonPanel: View {
    let title: String
    let systemImage: String
    let primaryText: String
    let details: [ObservationDetail]
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)

            Text(primaryText)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if !details.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(details) { detail in
                        CompactResultRow(label: detail.label, value: detail.value)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

private struct ValidationMetrics: View {
    let result: AIAnalysisResult

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                CompactResultRow(
                    label: "Confidence",
                    value: "\(Int((result.confidence * 100).rounded()))%"
                )

                Spacer()

                CompactResultRow(
                    label: "Should keep sample",
                    value: result.shouldSave ? "Yes" : "No"
                )
            }

            ProgressView(value: result.confidence)
                .tint(result.shouldSave ? .teal : .orange)

            CompactResultRow(label: "Recommended action", value: result.recommendation)
        }
    }
}

private struct ObservationDetail: Identifiable {
    let label: String
    let value: String

    var id: String {
        label
    }
}

private extension Array where Element == ObservationDetail {
    mutating func appendIfPresent(label: String, value: String?) {
        guard let value,
              !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return
        }

        append(ObservationDetail(label: label, value: value))
    }
}

private extension Optional where Wrapped == Bool {
    var fieldValue: String? {
        guard let value = self else {
            return nil
        }

        return value ? "Visible" : "Not visible"
    }
}

private struct DecisionBadge: View {
    let title: String
    let message: String
    let systemImage: String
    let tint: Color

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(tint)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 4) {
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

private struct CompactResultRow: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            Text(value)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct PrimaryActionLabel: View {
    let title: String
    let systemImage: String

    var body: some View {
        Label(title, systemImage: systemImage)
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .foregroundStyle(.white)
            .background(Color.teal, in: RoundedRectangle(cornerRadius: 8))
    }
}

private struct SecondaryActionLabel: View {
    let title: String
    let systemImage: String

    var body: some View {
        Label(title, systemImage: systemImage)
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .foregroundStyle(.teal)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
    }
}

private struct DestructiveActionLabel: View {
    let title: String
    let systemImage: String

    var body: some View {
        Label(title, systemImage: systemImage)
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .foregroundStyle(.red)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
    }
}

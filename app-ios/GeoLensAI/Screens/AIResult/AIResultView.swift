import SwiftUI
import UIKit

struct AIResultView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @EnvironmentObject private var navigation: AppNavigation
    @EnvironmentObject private var scanSessionStore: ScanSessionStore

    @State private var didDiscardPhoto = false
    @State private var showDiscardConfirmation = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                PageHeader(
                    title: "Decision",
                    subtitle: "Compare your notes with the AI observations",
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
        .confirmationDialog(
            "Discard This Photo?",
            isPresented: $showDiscardConfirmation,
            titleVisibility: .visible
        ) {
            Button("Discard Photo", role: .destructive) {
                discardPhoto()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes the current photo, analysis, and unsaved notes.")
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
                SectionBlock(title: "Analyzing Photo", systemImage: "sparkles") {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Looking for visible geological features")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }

                    Text("Use this analysis as a guide. Confirm mineral identity or grade with laboratory testing.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            case .ready(let result):
                validationSection(session, result: result)
                nextStepSection(result)
            case .failed(let failure):
                SectionBlock(title: "Analysis Issue", systemImage: "exclamationmark.triangle") {
                    DecisionBadge(
                        title: failure.title,
                        message: failure.displayMessage,
                        systemImage: "exclamationmark.triangle",
                        tint: .orange
                    )

                    if failure.kind == .quotaExceeded {
                        PrimaryButton(title: "View Plan", systemImage: "person.crop.circle") {
                            navigation.selectedTab = .account
                        }

                        Button {
                            navigation.selectedTab = .analysis
                        } label: {
                            SecondaryActionLabel(title: "Cancel", systemImage: "xmark.circle")
                        }
                        .buttonStyle(.plain)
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
                            retakePhoto()
                        } label: {
                            SecondaryActionLabel(title: "Retake Photo", systemImage: "camera.viewfinder")
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        } else {
            SectionBlock(title: "No Photo", systemImage: "viewfinder") {
                DecisionBadge(
                    title: "No photo to analyze",
                    message: "Go to Scan and take a photo or choose one from your library.",
                    systemImage: "camera.viewfinder",
                    tint: .secondary
                )

                PrimaryButton(title: "Go to Scan", systemImage: "viewfinder") {
                    returnToScan()
                }
            }
        }
    }

    @ViewBuilder
    private func scanSummary(_ session: ScanSession) -> some View {
        SectionBlock(title: "Current Photo", systemImage: "camera.viewfinder") {
            if let storedImage = session.storedImage {
                StoredPhotoPreview(storedImage: storedImage)
            }

            CompactResultRow(label: "Photo type", value: session.captureMetadata.captureMode.title)
            if let magnification = session.captureMetadata.magnification {
                CompactResultRow(label: "Magnification", value: magnification)
            }
            CompactResultRow(label: "Captured", value: session.capturedAt.formatted(date: .abbreviated, time: .shortened))
            CompactResultRow(label: "Orientation", value: session.captureMetadata.orientation)
        }
    }

    @ViewBuilder
    private func validationSection(_ session: ScanSession, result: AIAnalysisResult) -> some View {
        SectionBlock(title: "Compare Observations", systemImage: "rectangle.split.2x1") {
            HumanAIComparisonView(
                humanObservation: session.fieldObservation,
                aiObservation: result.fieldObservation,
                result: result
            )

            Divider()

            ValidationMetrics(result: result)

            DecisionBadge(
                title: result.shouldSave ? "Save this sample" : "Retake recommended",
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
                    PrimaryActionLabel(title: "Save Sample", systemImage: "tray.and.arrow.down")
                }
                .buttonStyle(.plain)

                Button {
                    retakePhoto()
                } label: {
                    SecondaryActionLabel(title: "Retake Photo", systemImage: "camera.viewfinder")
                }
                .buttonStyle(.plain)

                Button(role: .destructive) {
                    showDiscardConfirmation = true
                } label: {
                    DestructiveActionLabel(title: "Discard Photo", systemImage: "trash")
                }
                .buttonStyle(.plain)
            } else {
                Button {
                    retakePhoto()
                } label: {
                    PrimaryActionLabel(title: "Retake Photo", systemImage: "camera.viewfinder")
                }
                .buttonStyle(.plain)

                NavigationLink {
                    NewSampleView()
                } label: {
                    SecondaryActionLabel(title: "Save Anyway", systemImage: "tray.and.arrow.down")
                }
                .buttonStyle(.plain)

                Button(role: .destructive) {
                    showDiscardConfirmation = true
                } label: {
                    DestructiveActionLabel(title: "Discard Photo", systemImage: "trash")
                }
                .buttonStyle(.plain)
            }

            Divider()

            Button {
                navigation.selectedTab = .reports
            } label: {
                SecondaryActionLabel(title: "View Full Report", systemImage: "doc.text.magnifyingglass")
            }
            .buttonStyle(.plain)
        }
    }

    private var discardCompletionSection: some View {
        SectionBlock(title: "Photo Discarded", systemImage: "checkmark.circle") {
            DecisionBadge(
                title: "Photo discarded",
                message: "The active scan was cleared. Return to Scan when you are ready to capture another field photo.",
                systemImage: "trash",
                tint: .secondary
            )

            Button {
                returnToScan()
            } label: {
                SecondaryActionLabel(title: "Return to Scan", systemImage: "viewfinder")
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
        returnToScan()
    }

    private func discardPhoto() {
        scanSessionStore.cancelSession()
        didDiscardPhoto = true
    }

    private func returnToScan() {
        navigation.selectedTab = .scan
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
            title: "Your notes",
            systemImage: "person",
            primaryText: humanNotes,
            details: humanDetails,
            tint: .secondary
        )
    }

    private var aiPanel: some View {
        ObservationComparisonPanel(
            title: "AI observations",
            systemImage: "sparkles",
            primaryText: result.summary,
            details: aiDetails,
            tint: result.shouldSave ? .teal : .orange
        )
    }

    private var humanNotes: String {
        guard let notes = humanObservation?.humanNotes.trimmingCharacters(in: .whitespacesAndNewlines),
              !notes.isEmpty else {
            return "No notes added."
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
                    label: "Save recommendation",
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

import SwiftUI

struct AIWorkbenchView: View {
    @EnvironmentObject private var scanSessionStore: ScanSessionStore

    private let samples = MockData.samples

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                PageHeader(
                    title: "AI Field Read",
                    subtitle: "Capture → Analyze → Decide → Save",
                    systemImage: "sparkles"
                )

                VStack(spacing: 12) {
                    NavigationLink {
                        CaptureView(sample: samples[0])
                    } label: {
                        AIWorkbenchAction()
                    }
                    .buttonStyle(.plain)

                    SectionBlock(title: "Active Scan Session", systemImage: "viewfinder") {
                        activeScanSessionContent
                    }
                }
                .padding(.horizontal)
            }
            .padding(.bottom, 24)
        }
        .background(Color(.systemGroupedBackground))
    }

    @ViewBuilder
    private var activeScanSessionContent: some View {
        switch scanSessionStore.status {
        case .empty:
            InlineWorkbenchState(
                title: "No scan session",
                message: "Start from Scan to create a temporary field read.",
                systemImage: "viewfinder"
            )
        case .loading:
            HStack(spacing: 10) {
                ProgressView()
                Text("Checking current photo")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
            }
        case .ready:
            if let session = scanSessionStore.readySession {
                ActiveScanRow(session: session)

                if let result = session.aiAnalysisResult {
                    if result.shouldSave {
                        NavigationLink {
                            NewSampleView()
                        } label: {
                            DecisionRow(
                                title: "Prepare Local Draft",
                                subtitle: result.recommendation,
                                systemImage: "tray.and.arrow.down"
                            )
                        }
                        .buttonStyle(.plain)
                    } else {
                        NavigationLink {
                            CaptureView(sample: samples[0])
                        } label: {
                            DecisionRow(
                                title: "Retake Photo",
                                subtitle: result.recommendation,
                                systemImage: "camera.viewfinder"
                            )
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    NavigationLink {
                        AIResultView(sample: samples[0])
                    } label: {
                        DecisionRow(
                            title: "Analyze Photo",
                            subtitle: "Run field decision support before saving",
                            systemImage: "sparkles"
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        case .error(let message):
            InlineWorkbenchState(
                title: "Scan needs retry",
                message: message,
                systemImage: "exclamationmark.triangle"
            )

            PrimaryButton(title: "Retake", systemImage: "arrow.clockwise") {
                Task {
                    await scanSessionStore.retryMockScan()
                }
            }
        }
    }
}

private struct AIWorkbenchAction: View {
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "sparkles.rectangle.stack")
                .font(.system(size: 40))
                .foregroundStyle(.indigo)

            VStack(alignment: .leading, spacing: 4) {
                Text("Capture and analyze")
                    .font(.headline)
                    .foregroundStyle(.primary)

                Text("One photo, one local decision")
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

private struct AIQueueRow: View {
    let sample: SamplePreview

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "sparkles")
                .foregroundStyle(.indigo)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 4) {
                Text("Sample \(sample.sampleNumber)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Text(sample.recommendation)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer()

            Text("\(Int(sample.confidence * 100))%")
                .font(.caption.monospacedDigit().weight(.semibold))
                .foregroundStyle(.secondary)
        }
    }
}

private struct DecisionRow: View {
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

private struct ActiveScanRow: View {
    let session: ScanSession

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "checkmark.seal")
                .foregroundStyle(.teal)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 4) {
                Text(session.scanType)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Text(session.aiFieldReadSummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }

            Spacer()

            Text("\(Int(session.confidence * 100))%")
                .font(.caption.monospacedDigit().weight(.semibold))
                .foregroundStyle(.secondary)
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
            }

            Spacer(minLength: 0)
        }
    }
}

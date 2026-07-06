import SwiftUI

struct CaptureView: View {
    @EnvironmentObject private var scanSessionStore: ScanSessionStore

    let sample: SamplePreview

    @State private var showCaptured = false

    init(sample: SamplePreview = MockData.samples[0]) {
        self.sample = sample
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                PageHeader(
                    title: "Scan",
                    subtitle: "Rock or microscope AI field read",
                    systemImage: "viewfinder"
                )

                VStack(spacing: 14) {
                    ScanFlowIndicator()

                    scanSessionStatus

                    ZStack {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(.black.gradient)
                            .aspectRatio(3 / 4, contentMode: .fit)

                        VStack(spacing: 14) {
                            Image(systemName: "viewfinder")
                                .font(.system(size: 54, weight: .light))
                                .foregroundStyle(.white.opacity(0.85))

                            Text("Scan Placeholder")
                                .font(.headline)
                                .foregroundStyle(.white)

                            Text("Real camera and microscope capture will connect here later.")
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.72))
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 32)
                        }
                    }

                    HStack(spacing: 12) {
                        CaptureControl(title: "Rock", systemImage: "mountain.2")
                        CaptureControl(title: "Scope", systemImage: "scope")
                        CaptureControl(title: "Macro", systemImage: "camera.macro")
                    }

                    PrimaryButton(title: scanSessionStore.readySession == nil ? "Scan Frame" : "Rescan Frame", systemImage: "camera.viewfinder") {
                        Task {
                            await scanSessionStore.startMockScan()
                            showCaptured = true
                        }
                    }

                    Button {
                        scanSessionStore.setMockError()
                    } label: {
                        Label("Mark frame unreadable", systemImage: "exclamationmark.triangle")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(.orange)

                    NavigationLink {
                        AIResultView(sample: sample)
                    } label: {
                        FlowActionRow(
                            title: "Analyze scan",
                            subtitle: scanSessionStore.readySession == nil ? "Scan a frame first" : "Open AI initial read",
                            systemImage: "sparkles"
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(scanSessionStore.readySession == nil)

                    NavigationLink {
                        NewSampleView()
                    } label: {
                        FlowActionRow(
                            title: "Save as sample",
                            subtitle: "Create sample after deciding it matters",
                            systemImage: "tray.and.arrow.down"
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(scanSessionStore.readySession == nil)

                    if scanSessionStore.hasSession {
                        Button(role: .cancel) {
                            scanSessionStore.cancelSession()
                        } label: {
                            Label("Cancel scan session", systemImage: "xmark.circle")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(.horizontal)
            }
            .padding(.bottom, 24)
        }
        .background(Color(.systemGroupedBackground))
        .navigationBarTitleDisplayMode(.inline)
        .alert("Frame scanned", isPresented: $showCaptured) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("This scaffold does not store camera images yet.")
        }
    }

    @ViewBuilder
    private var scanSessionStatus: some View {
        switch scanSessionStore.status {
        case .empty:
            ScanStatusPanel(
                title: "No active scan",
                message: "Scan a rock or microscope frame to create a temporary session.",
                systemImage: "viewfinder",
                tint: .secondary
            )
        case .loading:
            HStack(spacing: 10) {
                ProgressView()
                Text("Analyzing mock scan")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(14)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
        case .ready:
            if let session = scanSessionStore.readySession {
                ScanStatusPanel(
                    title: "Scan ready",
                    message: "\(session.scanType) • \(Int(session.confidence * 100))% confidence • \(session.recommendedNextStep)",
                    systemImage: "checkmark.seal",
                    tint: .teal
                )
            }
        case .error(let message):
            VStack(alignment: .leading, spacing: 10) {
                ScanStatusPanel(
                    title: "Scan error",
                    message: message,
                    systemImage: "exclamationmark.triangle",
                    tint: .orange
                )

                PrimaryButton(title: "Retry scan", systemImage: "arrow.clockwise") {
                    Task {
                        await scanSessionStore.retryMockScan()
                    }
                }
            }
        }
    }
}

private struct ScanStatusPanel: View {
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
        .padding(14)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct ScanFlowIndicator: View {
    private let steps = [
        ("Scan", "viewfinder"),
        ("Analyze", "sparkles"),
        ("Save", "tray.and.arrow.down"),
        ("Report", "doc.richtext")
    ]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(steps, id: \.0) { step in
                VStack(spacing: 6) {
                    Image(systemName: step.1)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.teal)

                    Text(step.0)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
            }
        }
    }
}

private struct CaptureControl: View {
    let title: String
    let systemImage: String

    var body: some View {
        Label(title, systemImage: systemImage)
            .font(.caption.weight(.semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(Color(.secondarySystemBackground), in: Capsule())
    }
}

private struct FlowActionRow: View {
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

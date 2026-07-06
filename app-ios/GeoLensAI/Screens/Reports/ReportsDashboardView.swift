import SwiftUI

struct ReportsDashboardView: View {
    private let samples = MockData.samples

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                PageHeader(
                    title: "Field Summaries",
                    subtitle: "Review and export reports",
                    systemImage: "doc.richtext"
                )

                VStack(spacing: 12) {
                    SectionBlock(title: "Ready To Export", systemImage: "square.and.arrow.up") {
                        ForEach(samples.prefix(2)) { sample in
                            NavigationLink {
                                ReportPreviewView(sample: sample)
                            } label: {
                                ReportQueueRow(sample: sample)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    SectionBlock(title: "Export Pipeline", systemImage: "arrow.up.doc") {
                        ExportStageRow(title: "AI summary", status: "Ready", color: .teal, systemImage: "sparkles")
                        ExportStageRow(title: "Sample metadata", status: "Ready", color: .teal, systemImage: "list.clipboard")
                        ExportStageRow(title: "Photos", status: "Placeholder", color: .orange, systemImage: "photo.stack")
                        ExportStageRow(title: "PDF layout", status: "Stub", color: .orange, systemImage: "doc.text")
                    }
                }
                .padding(.horizontal)
            }
            .padding(.bottom, 24)
        }
        .background(Color(.systemGroupedBackground))
    }
}

private struct ReportQueueRow: View {
    let sample: SamplePreview

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "doc.richtext")
                .foregroundStyle(.teal)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 4) {
                Text("Sample \(sample.sampleNumber)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Text("\(sample.mineName) • \(sample.economicPotential) potential")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption.bold())
                .foregroundStyle(.tertiary)
        }
    }
}

private struct ExportStageRow: View {
    let title: String
    let status: String
    let color: Color
    let systemImage: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage)
                .foregroundStyle(color)
                .frame(width: 24)

            Text(title)
                .font(.subheadline)

            Spacer()

            Text(status)
                .font(.caption.weight(.semibold))
                .foregroundStyle(color)
        }
    }
}

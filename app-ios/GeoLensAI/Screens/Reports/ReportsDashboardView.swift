import SwiftUI

struct ReportsDashboardView: View {
    private let samples = MockData.samples

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                PageHeader(
                    title: "Field Summaries",
                    subtitle: "Project insights, trends, and exports",
                    systemImage: "doc.richtext"
                )

                VStack(spacing: 12) {
                    SectionBlock(title: "Portfolio Trends", systemImage: "chart.line.uptrend.xyaxis") {
                        ReportInsightRow(
                            title: "Saved records",
                            value: "\(samples.count)",
                            detail: "Across \(projectSummaries.count) active projects"
                        )
                        ReportInsightRow(
                            title: "Average AI confidence",
                            value: "\(Int(averageConfidence * 100))%",
                            detail: "Decision-support confidence across saved records"
                        )
                        ReportInsightRow(
                            title: "Follow-up candidates",
                            value: "\(followUpCandidateCount)",
                            detail: "Medium or high economic-potential summaries"
                        )
                    }

                    SectionBlock(title: "Project Summaries", systemImage: "folder") {
                        ForEach(projectSummaries) { summary in
                            ProjectSummaryRow(summary: summary)
                        }
                    }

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

    private var averageConfidence: Double {
        guard !samples.isEmpty else {
            return 0
        }
        return samples.map(\.confidence).reduce(0, +) / Double(samples.count)
    }

    private var followUpCandidateCount: Int {
        samples.filter { ["medium", "high"].contains($0.economicPotential.lowercased()) }.count
    }

    private var projectSummaries: [ProjectReportSummary] {
        Dictionary(grouping: samples, by: \.project)
            .map { project, samples in
                let confidence = samples.map(\.confidence).reduce(0, +) / Double(samples.count)
                return ProjectReportSummary(
                    project: project,
                    sampleCount: samples.count,
                    averageConfidence: confidence
                )
            }
            .sorted { $0.project < $1.project }
    }
}

private struct ProjectReportSummary: Identifiable {
    let project: String
    let sampleCount: Int
    let averageConfidence: Double

    var id: String { project }
}

private struct ReportInsightRow: View {
    let title: String
    let value: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            Text(value)
                .font(.title3.monospacedDigit().weight(.bold))
                .foregroundStyle(.teal)
        }
    }
}

private struct ProjectSummaryRow: View {
    let summary: ProjectReportSummary

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "folder.fill")
                .foregroundStyle(.teal)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 3) {
                Text(summary.project)
                    .font(.subheadline.weight(.semibold))
                Text("\(summary.sampleCount) saved records")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Text("\(Int(summary.averageConfidence * 100))%")
                .font(.caption.monospacedDigit().weight(.semibold))
                .foregroundStyle(.secondary)
        }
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

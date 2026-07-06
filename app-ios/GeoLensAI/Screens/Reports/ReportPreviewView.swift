import SwiftUI

struct ReportPreviewView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @StateObject private var viewModel: ReportPreviewViewModel

    let sample: SamplePreview

    init(sample: SamplePreview) {
        self.sample = sample
        _viewModel = StateObject(wrappedValue: ReportPreviewViewModel(sampleID: sample.id))
    }

    var body: some View {
        let report = viewModel.latestReport

        ScrollView {
            VStack(spacing: 16) {
                PageHeader(
                    title: "Field Summary",
                    subtitle: "Export preview • Sample \(sample.sampleNumber)",
                    systemImage: "doc.text.magnifyingglass"
                )

                statusBanner

                VStack(spacing: 12) {
                    SectionBlock(title: "Cover", systemImage: "doc.richtext") {
                        Text("GeoLens AI Field Summary")
                            .font(.title3.bold())
                        Text("\(sample.project) • \(sample.mineName)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)

                        reportSummary(report)
                    }

                    SectionBlock(title: "Sample Metadata", systemImage: "list.clipboard") {
                        ReportLine(label: "Sample", value: sample.sampleNumber)
                        ReportLine(label: "Collector", value: sample.collector)
                        ReportLine(label: "Type", value: sample.sampleType)
                        ReportLine(label: "Location", value: sample.location)
                    }

                    SectionBlock(title: "AI Field Read", systemImage: "sparkles") {
                        Text(sample.texture)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(sample.recommendation)
                            .font(.subheadline)
                    }

                    SectionBlock(title: "Photos", systemImage: "photo.stack") {
                        ReportPhotoStripPlaceholder()
                    }

                    SectionBlock(title: "Export Notes", systemImage: "square.and.arrow.up") {
                        Text("Current report support is metadata and preview only. Full PDF layout remains a later workflow.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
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
        switch viewModel.state {
        case .idle:
            EmptyView()
        case .loading:
            HStack(spacing: 10) {
                ProgressView()
                Text("Loading report metadata")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal)
        case .loaded:
            EmptyView()
        case .empty:
            InlineReportState(
                title: "No report metadata",
                message: "A field summary will use metadata once a report has been generated.",
                systemImage: "doc.richtext"
            )
            .padding(.horizontal)
        case .failed(let message):
            VStack(alignment: .leading, spacing: 10) {
                Label("Could not load report metadata", systemImage: "exclamationmark.triangle")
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
    private func reportSummary(_ report: ReportDTO?) -> some View {
        if let report {
            ReportLine(label: "Report type", value: report.reportType)
            ReportLine(label: "Created", value: report.createdAt.formatted(date: .abbreviated, time: .shortened))
            ReportLine(label: "URL", value: report.reportURL)
        } else {
            InlineReportState(
                title: "Metadata pending",
                message: "Report type and URL will appear here when available for export.",
                systemImage: "doc.richtext"
            )
        }
    }

    private func loadIfNeeded() async {
        if case .idle = viewModel.state {
            await viewModel.load(repository: environment.repository)
        }
    }
}

private struct ReportPhotoStripPlaceholder: View {
    var body: some View {
        HStack(spacing: 10) {
            ForEach(["Overview", "Macro", "Scope"], id: \.self) { label in
                VStack(spacing: 6) {
                    Image(systemName: "photo")
                        .foregroundStyle(.secondary)
                    Text(label)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 72)
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(.quaternary, style: StrokeStyle(lineWidth: 1, dash: [5]))
                )
            }
        }
    }
}

private struct ReportLine: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .top) {
            Text(label)
                .foregroundStyle(.secondary)
                .frame(width: 88, alignment: .leading)
            Spacer()
            Text(value)
                .fontWeight(.medium)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .font(.subheadline)
    }
}

private struct InlineReportState: View {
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

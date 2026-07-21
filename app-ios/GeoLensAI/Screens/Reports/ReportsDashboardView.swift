import SwiftUI

struct ReportsDashboardView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @EnvironmentObject private var navigation: AppNavigation
    @EnvironmentObject private var scanSessionStore: ScanSessionStore

    @StateObject private var viewModel = ReportsDashboardViewModel()

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                PageHeader(
                    title: "AI Reports",
                    subtitle: "Readable field decisions, with details on demand",
                    systemImage: "doc.richtext"
                )

                VStack(spacing: 12) {
                    if let activeReport {
                        activeReportSection(activeReport)
                    }

                    savedReportsContent
                }
                .padding(.horizontal)
            }
            .padding(.bottom, 24)
        }
        .background(Color(.systemGroupedBackground))
        .task(id: navigation.selectedTab) {
            guard navigation.selectedTab == .reports else { return }
            await viewModel.load(repository: environment.repository)
        }
        .refreshable {
            await viewModel.load(repository: environment.repository)
        }
    }

    private var activeReport: AIReport? {
        guard let session = scanSessionStore.readySession else { return nil }
        return AIReportMapper.report(from: session)
    }

    private func activeReportSection(_ report: AIReport) -> some View {
        SectionBlock(title: "Current Analysis", systemImage: "sparkles.rectangle.stack") {
            NavigationLink {
                AIReportView(report: report)
            } label: {
                ReportDashboardRow(report: report, badge: "NEW")
            }
            .buttonStyle(.plain)

            Text("This in-session report remains available here while you decide whether to save the sample.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var savedReportsContent: some View {
        switch viewModel.state {
        case .idle, .loading:
            SectionBlock(title: "Saved Reports", systemImage: "tray.full") {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Loading saved analysis reports")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
            }
        case .loaded(let samples):
            SectionBlock(title: "Saved Reports", systemImage: "tray.full") {
                ForEach(Array(samples.enumerated()), id: \.element.id) { index, sample in
                    if index > 0 {
                        Divider()
                    }

                    NavigationLink {
                        ReportPreviewView(sample: sample)
                    } label: {
                        ReportDashboardRow(report: AIReportMapper.report(from: sample))
                    }
                    .buttonStyle(.plain)
                }
            }
        case .empty:
            if activeReport == nil {
                EmptyState(
                    title: "No reports yet",
                    message: "Complete an analysis in Scan to create the first structured AI report.",
                    systemImage: "doc.text.magnifyingglass"
                )
            } else {
                SectionBlock(title: "Saved Reports", systemImage: "tray.full") {
                    Text("No saved sample reports yet. The current analysis is available above.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        case .failed(let message):
            SectionBlock(title: "Saved Reports Unavailable", systemImage: "exclamationmark.triangle") {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                PrimaryButton(title: "Retry", systemImage: "arrow.clockwise") {
                    Task {
                        await viewModel.load(repository: environment.repository)
                    }
                }
            }
        }
    }
}

private struct ReportDashboardRow: View {
    let report: AIReport
    var badge: String?

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.title3)
                .foregroundStyle(.teal)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(report.sampleNumber.map { "Sample \($0)" } ?? report.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)

                    if let badge {
                        Text(badge)
                            .font(.caption2.bold())
                            .foregroundStyle(.teal)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.teal.opacity(0.1), in: Capsule())
                    }
                }

                Text(report.summary.first ?? "Structured field report")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)

                HStack(spacing: 8) {
                    DashboardTag(text: report.economicPotential.level.rawValue, tint: potentialColor)
                    DashboardTag(
                        text: report.confidence.overall.formatted(.percent.precision(.fractionLength(0))),
                        tint: .teal
                    )
                }
            }

            Spacer(minLength: 8)

            Image(systemName: "chevron.right")
                .font(.caption.bold())
                .foregroundStyle(.tertiary)
                .padding(.top, 4)
        }
        .contentShape(Rectangle())
        .padding(.vertical, 2)
    }

    private var potentialColor: Color {
        switch report.economicPotential.level {
        case .low: return .secondary
        case .medium: return .orange
        case .high: return .red
        case .uncertain: return .indigo
        }
    }
}

private struct DashboardTag: View {
    let text: String
    let tint: Color

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(tint.opacity(0.1), in: Capsule())
    }
}

@MainActor
private final class ReportsDashboardViewModel: ObservableObject {
    enum State: Equatable {
        case idle
        case loading
        case loaded([SamplePreview])
        case empty
        case failed(String)
    }

    @Published private(set) var state: State = .idle

    func load(repository: any GeoLensRepository) async {
        state = .loading

        do {
            let projects = (try? await repository.listProjects()) ?? []
            let projectNames = Dictionary(uniqueKeysWithValues: projects.map { ($0.id, $0.name) })
            let sampleDTOs = try await repository.listSamples(projectID: nil)
            var previews: [SamplePreview] = []

            for sampleDTO in sampleDTOs {
                let fallback = MockData.samples.first { $0.sampleNumber == sampleDTO.sampleNumber }
                var preview = SamplePreview(
                    dto: sampleDTO,
                    projectName: projectNames[sampleDTO.projectID],
                    fallback: fallback
                )

                if let aiResults = try? await repository.listAIResults(sampleID: sampleDTO.id),
                   let latestResult = aiResults.max(by: { $0.createdAt < $1.createdAt }) {
                    preview = preview.applying(aiResult: latestResult)
                }

                previews.append(preview)
            }

            state = previews.isEmpty ? .empty : .loaded(previews)
        } catch {
            state = .failed(error.localizedDescription)
        }
    }
}

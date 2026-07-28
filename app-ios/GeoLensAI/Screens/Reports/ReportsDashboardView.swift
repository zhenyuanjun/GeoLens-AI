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
                    subtitle: "Analysis summaries and recommended next steps",
                    systemImage: "doc.richtext"
                )

                VStack(spacing: 12) {
                    if let activeReport {
                        activeReportSection(activeReport)
                    }

                    if let failure = viewModel.refreshFailure {
                        preservedReportsWarning(failure)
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

    private func preservedReportsWarning(_ failure: AppFailure) -> some View {
        SectionBlock(title: failure.title, systemImage: "exclamationmark.triangle") {
            Text("\(failure.displayMessage) Available reports remain below; some saved details may be missing until retry succeeds.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            PrimaryButton(title: "Try Again", systemImage: "arrow.clockwise") {
                Task {
                    await viewModel.load(repository: environment.repository)
                }
            }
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

            Text("This report stays available while you decide whether to save the sample.")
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
                VStack(spacing: 12) {
                    EmptyState(
                        title: "No reports yet",
                        message: "Analyze a photo to create your first report.",
                        systemImage: "doc.text.magnifyingglass"
                    )

                    PrimaryButton(title: "Scan a Sample", systemImage: "viewfinder") {
                        navigation.selectedTab = .scan
                    }
                }
            } else {
                SectionBlock(title: "Saved Reports", systemImage: "tray.full") {
                    Text("Save the sample to add this report to Saved Reports.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        case .failed(let failure):
            SectionBlock(title: "Saved Reports Unavailable", systemImage: "exclamationmark.triangle") {
                Text(failure.displayMessage)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                PrimaryButton(title: "Try Again", systemImage: "arrow.clockwise") {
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
            RepresentativeImageView(
                image: report.representativeImage,
                height: 76,
                preferThumbnail: true,
                cornerRadius: 9
            )
            .frame(width: 76)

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

                Text(report.executiveSummary)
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
        case failed(AppFailure)
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var refreshFailure: AppFailure?

    private var cachedSamples: [SamplePreview] = []

    func load(repository: any GeoLensRepository) async {
        refreshFailure = nil
        if cachedSamples.isEmpty {
            state = .loading
        }

        do {
            var partialFailure: AppFailure?
            let projects: [ProjectDTO]
            do {
                projects = try await repository.listProjects()
            } catch {
                projects = []
                partialFailure = AppFailure.presenting(error, context: .reports)
            }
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

                do {
                    let aiResults = try await repository.listAIResults(sampleID: sampleDTO.id)
                    if let latestResult = aiResults.max(by: { $0.createdAt < $1.createdAt }) {
                        preview = preview.applying(aiResult: latestResult)
                    }
                } catch {
                    partialFailure = partialFailure
                        ?? AppFailure.presenting(error, context: .reports)
                }

                do {
                    let photos = try await repository.samplePhotos(sampleID: sampleDTO.id)
                    preview = preview.applying(representativeImage: photos.representativeImage)
                } catch {
                    partialFailure = partialFailure
                        ?? AppFailure.presenting(error, context: .reports)
                }

                previews.append(preview)
            }

            cachedSamples = previews
            state = previews.isEmpty ? .empty : .loaded(previews)
            refreshFailure = partialFailure
        } catch is CancellationError {
            if cachedSamples.isEmpty {
                state = .idle
            } else {
                state = .loaded(cachedSamples)
            }
        } catch {
            let failure = AppFailure.presenting(error, context: .reports)
            if cachedSamples.isEmpty {
                state = .failed(failure)
            } else {
                state = .loaded(cachedSamples)
                refreshFailure = failure
            }
        }
    }
}

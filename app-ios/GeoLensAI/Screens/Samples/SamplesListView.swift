import SwiftUI

struct SamplesListView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @StateObject private var viewModel = SamplesListViewModel()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageHeader(
                    title: "Saved Samples",
                    subtitle: "Archive created after scan decisions",
                    systemImage: "tray.full"
                )

                NavigationLink {
                    NewSampleView()
                } label: {
                    Label("Save scan as sample", systemImage: "tray.and.arrow.down")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
                .tint(.teal)
                .padding(.horizontal)

                content
            }
            .padding(.bottom, 24)
        }
        .background(Color(.systemGroupedBackground))
        .task {
            await loadSamples()
        }
        .refreshable {
            await viewModel.loadSamples(repository: environment.repository)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .idle, .loading:
            loadingState
        case .loaded(let samples):
            sampleCards(samples)
        case .empty:
            EmptyState(
                title: "No samples yet",
                message: "Scan first, then save meaningful AI reads as samples.",
                systemImage: "tray"
            )
            .padding(.horizontal)
        case .failed(let message):
            VStack(spacing: 12) {
                EmptyState(
                    title: "Could not load samples",
                    message: message,
                    systemImage: "exclamationmark.triangle"
                )

                PrimaryButton(title: "Retry", systemImage: "arrow.clockwise") {
                    Task {
                        await viewModel.loadSamples(repository: environment.repository)
                    }
                }
            }
            .padding(.horizontal)
        }
    }

    private var loadingState: some View {
        VStack(spacing: 12) {
            ProgressView()
            Text("Loading samples")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(24)
    }

    private func sampleCards(_ samples: [SamplePreview]) -> some View {
        VStack(spacing: 12) {
            ForEach(samples) { sample in
                NavigationLink {
                    SampleDetailView(sample: sample)
                } label: {
                    SampleCard(sample: sample)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal)
    }

    private func loadSamples() async {
        if case .idle = viewModel.state {
            await viewModel.loadSamples(repository: environment.repository)
        }
    }
}

import SwiftUI

struct SamplesListView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @EnvironmentObject private var navigation: AppNavigation
    @StateObject private var viewModel = SamplesListViewModel()
    @State private var searchText = ""
    @State private var selectedStatus: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageHeader(
                    title: "Saved Samples",
                    subtitle: "Search and review persisted field records",
                    systemImage: "tray.full"
                )

                content
            }
            .padding(.bottom, 24)
        }
        .background(Color(.systemGroupedBackground))
        .searchable(text: $searchText, prompt: "Search saved samples")
        .task(id: navigation.selectedTab) {
            guard navigation.selectedTab == .samples else {
                return
            }
            await viewModel.loadSamples(repository: environment.repository)
        }
        .refreshable {
            await viewModel.loadSamples(repository: environment.repository)
        }
        .navigationDestination(item: $navigation.sampleDestination) { sample in
            SampleDetailView(sample: sample, showsSavedConfirmation: true)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .idle, .loading:
            loadingState
        case .loaded(let samples):
            filteredSampleContent(samples)
        case .empty:
            EmptyState(
                title: "No samples yet",
                message: "Persisted samples will appear here after a reviewed analysis is saved.",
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

    @ViewBuilder
    private func filteredSampleContent(_ samples: [SamplePreview]) -> some View {
        let filteredSamples = filteredSamples(from: samples)

        VStack(spacing: 12) {
            sampleFilter(statuses: availableStatuses(from: samples))

            if filteredSamples.isEmpty {
                EmptyState(
                    title: "No matching samples",
                    message: "Adjust the search text or status filter to see saved records.",
                    systemImage: "magnifyingglass"
                )
            } else {
                ForEach(filteredSamples) { sample in
                    NavigationLink {
                        SampleDetailView(sample: sample)
                    } label: {
                        SampleCard(sample: sample)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal)
    }

    private func sampleFilter(statuses: [String]) -> some View {
        Menu {
            Button("All statuses") {
                selectedStatus = nil
            }

            ForEach(statuses, id: \.self) { status in
                Button(status) {
                    selectedStatus = status
                }
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "line.3.horizontal.decrease.circle")
                    .foregroundStyle(.teal)

                Text(selectedStatus ?? "All statuses")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Spacer()

                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
            }
            .padding(12)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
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

    private func filteredSamples(from samples: [SamplePreview]) -> [SamplePreview] {
        samples.filter { sample in
            let matchesStatus = selectedStatus == nil || sample.status == selectedStatus
            let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !query.isEmpty else {
                return matchesStatus
            }

            let searchableText = [
                sample.sampleNumber,
                sample.project,
                sample.mineName,
                sample.collector,
                sample.sampleType,
                sample.status
            ].joined(separator: " ")

            return matchesStatus && searchableText.localizedCaseInsensitiveContains(query)
        }
    }

    private func availableStatuses(from samples: [SamplePreview]) -> [String] {
        Array(Set(samples.map(\.status))).sorted()
    }

}

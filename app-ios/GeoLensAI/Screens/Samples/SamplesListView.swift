import SwiftUI

struct SamplesListView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @EnvironmentObject private var navigation: AppNavigation
    @StateObject private var viewModel = SamplesListViewModel()
    @State private var searchText = ""
    @State private var selectedStatus: String?
    @State private var samplePendingDeletion: SamplePreview?

    var body: some View {
        List {
            PageHeader(
                title: "Saved Samples",
                subtitle: "Search and review your saved samples",
                systemImage: "tray.full"
            )
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)

            if let failure = viewModel.refreshFailure {
                preservedContentWarning(failure)
                    .sampleListRowStyle()
            }

            content
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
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
        .confirmationDialog(
            "Delete Sample?",
            isPresented: deleteConfirmationIsPresented,
            titleVisibility: .visible,
            presenting: samplePendingDeletion
        ) { sample in
            Button("Delete Sample \(sample.sampleNumber)", role: .destructive) {
                Task {
                    await viewModel.deleteSample(
                        id: sample.id,
                        repository: environment.repository
                    )
                }
            }

            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Deleting this sample will also permanently delete its linked AI report, photos, and analysis data.")
        }
        .alert("Could Not Delete Sample", isPresented: deleteErrorIsPresented) {
            Button("OK", role: .cancel) {
                viewModel.dismissDeleteError()
            }
        } message: {
            Text(viewModel.deleteFailure?.displayMessage ?? "The sample is still available. Try again later.")
        }
    }

    private func preservedContentWarning(_ failure: AppFailure) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(failure.title, systemImage: "exclamationmark.triangle")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.orange)

            Text("\(failure.displayMessage) Available samples remain below; some saved photos may be missing until retry succeeds.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Button {
                Task {
                    await viewModel.loadSamples(repository: environment.repository)
                }
            } label: {
                Label("Try Again", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.bordered)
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
            VStack(spacing: 12) {
                EmptyState(
                    title: "No saved samples yet",
                    message: "Samples you save after reviewing an analysis will appear here.",
                    systemImage: "tray"
                )

                PrimaryButton(title: "Scan a Sample", systemImage: "viewfinder") {
                    navigation.selectedTab = .scan
                }
            }
            .sampleListRowStyle()
        case .failed(let failure):
            VStack(spacing: 12) {
                EmptyState(
                    title: failure.title,
                    message: failure.displayMessage,
                    systemImage: "exclamationmark.triangle"
                )

                PrimaryButton(title: "Try Again", systemImage: "arrow.clockwise") {
                    Task {
                        await viewModel.loadSamples(repository: environment.repository)
                    }
                }
            }
            .sampleListRowStyle()
        }
    }

    @ViewBuilder
    private func filteredSampleContent(_ samples: [SamplePreview]) -> some View {
        let filteredSamples = filteredSamples(from: samples)

        sampleFilter(statuses: availableStatuses(from: samples))
            .sampleListRowStyle()

        if filteredSamples.isEmpty {
            EmptyState(
                title: "No matching samples",
                message: "Clear the search or choose All statuses to see saved samples.",
                systemImage: "magnifyingglass"
            )
            .sampleListRowStyle()
        } else {
            ForEach(filteredSamples) { sample in
                NavigationLink {
                    SampleDetailView(sample: sample)
                } label: {
                    sampleRow(sample)
                }
                .buttonStyle(.plain)
                .disabled(viewModel.isDeleting)
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(role: .destructive) {
                        samplePendingDeletion = sample
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                    .disabled(viewModel.isDeleting)
                }
                .sampleListRowStyle()
            }
        }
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
        .sampleListRowStyle()
    }

    private func sampleRow(_ sample: SamplePreview) -> some View {
        ZStack(alignment: .trailing) {
            SampleCard(sample: sample)
                .opacity(viewModel.deletingSampleID == sample.id ? 0.55 : 1)

            if viewModel.deletingSampleID == sample.id {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Deleting…")
                        .font(.caption.weight(.semibold))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.regularMaterial, in: Capsule())
                .padding(.trailing, 12)
            }
        }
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

    private var deleteConfirmationIsPresented: Binding<Bool> {
        Binding(
            get: { samplePendingDeletion != nil },
            set: { isPresented in
                if !isPresented {
                    samplePendingDeletion = nil
                }
            }
        )
    }

    private var deleteErrorIsPresented: Binding<Bool> {
        Binding(
            get: { viewModel.deleteFailure != nil },
            set: { isPresented in
                if !isPresented {
                    viewModel.dismissDeleteError()
                }
            }
        )
    }
}

private extension View {
    func sampleListRowStyle() -> some View {
        listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}

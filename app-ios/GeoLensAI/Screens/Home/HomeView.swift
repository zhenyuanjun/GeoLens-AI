import SwiftUI

struct HomeView: View {
    private let latestSample = MockData.samples[0]

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                PageHeader(
                    title: "GeoLens AI",
                    subtitle: "Field mineral screening dashboard",
                    systemImage: "scope"
                )

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    MetricTile(value: "3", label: "Recent samples", color: .teal, systemImage: "tray.full")
                    MetricTile(value: "2", label: "AI reviewed", color: .indigo, systemImage: "sparkles")
                    MetricTile(value: "1", label: "Reports", color: .orange, systemImage: "doc.richtext")
                    MetricTile(value: "1", label: "Lab pending", color: .purple, systemImage: "testtube.2")
                }
                .padding(.horizontal)

                VStack(alignment: .leading, spacing: 12) {
                    Text("Recent Sample")
                        .font(.headline)

                    NavigationLink {
                        SampleDetailView(sample: latestSample)
                    } label: {
                        SampleCard(sample: latestSample)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal)

                VStack(spacing: 12) {
                    NavigationLink {
                        CaptureView(sample: latestSample)
                    } label: {
                        ActionRow(title: "Capture microscope photo", subtitle: "Sample \(latestSample.sampleNumber)", systemImage: "camera.viewfinder")
                    }
                    .buttonStyle(.plain)

                    NavigationLink {
                        AIResultView(sample: latestSample)
                    } label: {
                        ActionRow(title: "Review AI result", subtitle: latestSample.recommendation, systemImage: "sparkles")
                    }
                    .buttonStyle(.plain)

                    NavigationLink {
                        ReportPreviewView(sample: latestSample)
                    } label: {
                        ActionRow(title: "Preview field report", subtitle: "Photos, AI summary, lab notes", systemImage: "doc.text.magnifyingglass")
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal)
            }
            .padding(.bottom, 24)
        }
        .background(Color(.systemGroupedBackground))
        .navigationDestination(for: SamplePreview.self) { sample in
            SampleDetailView(sample: sample)
        }
    }
}

private struct MetricTile: View {
    let value: String
    let label: String
    let color: Color
    let systemImage: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(color)

            Text(value)
                .font(.title.bold())

            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct ActionRow: View {
    let title: String
    let subtitle: String
    let systemImage: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(.teal)
                .frame(width: 32)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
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

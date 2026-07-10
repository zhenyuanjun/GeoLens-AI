import SwiftUI

struct HomeView: View {
    private let latestSample = MockData.samples[0]
    private let secondSample = MockData.samples[1]

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                PageHeader(
                    title: "Field Mission",
                    subtitle: "Today's AI geology workspace",
                    systemImage: "mountain.2"
                )

                VStack(spacing: 12) {
                    MissionHero(sample: latestSample)

                    NavigationLink {
                        CaptureView(sample: latestSample)
                    } label: {
                        ScanActionCard()
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    QueueTile(value: "2", label: "Pending AI", color: .indigo, systemImage: "sparkles")
                    QueueTile(value: "1", label: "Pending save", color: .teal, systemImage: "tray.and.arrow.down")
                    QueueTile(value: "1", label: "Pending upload", color: .orange, systemImage: "icloud.and.arrow.up")
                    QueueTile(value: "3", label: "Scans today", color: .purple, systemImage: "viewfinder")
                }
                .padding(.horizontal)

                VStack(spacing: 12) {
                    NavigationLink {
                        AIWorkbenchView()
                    } label: {
                        MissionRow(
                            title: "Review AI field reads",
                            subtitle: "Confirm what should become a saved sample",
                            systemImage: "sparkles"
                        )
                    }
                    .buttonStyle(.plain)

                    NavigationLink {
                        AIWorkbenchView()
                    } label: {
                        MissionRow(
                            title: "Review AI decision",
                            subtitle: "Analyze a captured photo before creating a local draft",
                            systemImage: "checkmark.seal"
                        )
                    }
                    .buttonStyle(.plain)

                    NavigationLink {
                        SettingsView()
                    } label: {
                        MissionRow(
                            title: "Field setup",
                            subtitle: "Capture defaults and output settings",
                            systemImage: "slider.horizontal.3"
                        )
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal)

                SectionBlock(title: "Recent Activity", systemImage: "clock.arrow.circlepath") {
                    ActivityRow(
                        title: "AI read completed",
                        subtitle: "Sample \(latestSample.sampleNumber) needs save/report decision",
                        systemImage: "sparkles"
                    )
                    ActivityRow(
                        title: "Scan held for retake",
                        subtitle: "\(secondSample.mineName) microscope frame is low confidence",
                        systemImage: "camera.macro"
                    )
                    ActivityRow(
                        title: "Field summary ready",
                        subtitle: "Report metadata available for export",
                        systemImage: "doc.richtext"
                    )
                }
                .padding(.horizontal)
            }
            .padding(.bottom, 24)
        }
        .background(Color(.systemGroupedBackground))
    }
}

private struct MissionHero: View {
    let sample: SamplePreview

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Today's field mission")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .textCase(.uppercase)

                    Text("Scan, triage, save only what matters")
                        .font(.title2.bold())
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer()

                Image(systemName: "location.viewfinder")
                    .font(.title2)
                    .foregroundStyle(.teal)
            }

            Text("Start with a rock or microscope image, use AI for an initial field read, then decide whether to save a sample or export a field summary.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                MissionPill(text: sample.mineName, systemImage: "mappin.and.ellipse")
                MissionPill(text: "Field mode", systemImage: "switch.2")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct ScanActionCard: View {
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "viewfinder.circle.fill")
                .font(.system(size: 42))
                .foregroundStyle(.teal)

            VStack(alignment: .leading, spacing: 4) {
                Text("Quick Scan")
                    .font(.headline)
                    .foregroundStyle(.primary)

                Text("Rock or microscope photo")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Image(systemName: "chevron.right.circle")
                .font(.title3)
                .foregroundStyle(.tertiary)
        }
        .padding(16)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct QueueTile: View {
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
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct MissionRow: View {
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
                    .lineLimit(2)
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

private struct ActivityRow: View {
    let title: String
    let subtitle: String
    let systemImage: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: systemImage)
                .foregroundStyle(.teal)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)
        }
    }
}

private struct MissionPill: View {
    let text: String
    let systemImage: String

    var body: some View {
        Label(text, systemImage: systemImage)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Color(.tertiarySystemBackground), in: Capsule())
    }
}

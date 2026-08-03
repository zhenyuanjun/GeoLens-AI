import SwiftUI

struct SampleCard: View {
    let sample: SamplePreview

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            RepresentativeImageView(
                image: sample.representativeImage,
                height: 116,
                preferThumbnail: true,
                cornerRadius: 10
            )
            .frame(width: 104)

            VStack(alignment: .leading, spacing: 9) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Sample \(sample.sampleNumber)")
                            .font(.headline)
                        Text(sample.project)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 6)

                    StatusBadge(status: sample.status)
                }

                Text(sample.notes)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)

                HStack(spacing: 10) {
                    Label(sample.sampleType, systemImage: "cube")
                    Label(sample.economicPotential, systemImage: "gauge.with.dots.needle.33percent")
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
        .accessibilityElement(children: .combine)
    }
}

struct StatusBadge: View {
    let status: String

    var body: some View {
        Text(status)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .foregroundStyle(foregroundColor)
            .background(backgroundColor, in: Capsule())
    }

    private var foregroundColor: Color {
        switch status {
        case "Analyzed":
            return .teal
        case "Reported":
            return .indigo
        default:
            return .orange
        }
    }

    private var backgroundColor: Color {
        foregroundColor.opacity(0.14)
    }
}

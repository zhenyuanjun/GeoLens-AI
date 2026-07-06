import SwiftUI

struct SampleCard: View {
    let sample: SamplePreview

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Sample \(sample.sampleNumber)")
                        .font(.headline)
                    Text(sample.project)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                StatusBadge(status: sample.status)
            }

            Text(sample.notes)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)

            HStack(spacing: 12) {
                Label(sample.sampleType, systemImage: "cube")
                Label(sample.economicPotential, systemImage: "gauge.with.dots.needle.33percent")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(16)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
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

import SwiftUI

struct AIReportView: View {
    let report: AIReport

    @State private var showsDetails = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                PageHeader(
                    title: report.title,
                    subtitle: reportSubtitle,
                    systemImage: "doc.text.magnifyingglass"
                )

                ReportAtAGlanceCard(report: report)
                    .padding(.horizontal)

                VStack(spacing: 12) {
                    ReportSectionCard(number: 1, title: "Summary", systemImage: "text.badge.checkmark") {
                        ReportNumberedList(items: report.summary)
                    }

                    ReportSectionCard(number: 2, title: "Key Observations", systemImage: "eye") {
                        ReportNumberedList(items: report.keyObservations.map(\.text))
                    }

                    ReportSectionCard(number: 3, title: "Possible Minerals", systemImage: "diamond") {
                        VStack(spacing: 12) {
                            ForEach(report.possibleMinerals) { mineral in
                                ReportMineralRow(mineral: mineral)
                            }
                        }
                    }

                    ReportSectionCard(number: 4, title: "Geological Interpretation", systemImage: "mountain.2") {
                        ReportNumberedList(items: report.geologicalInterpretation.map(\.text))
                    }

                    ReportSectionCard(number: 5, title: "Economic Potential", systemImage: "chart.bar.fill") {
                        ReportEconomicPotentialView(potential: report.economicPotential)
                    }

                    ReportSectionCard(number: 6, title: "Recommended Next Steps", systemImage: "arrow.triangle.branch") {
                        ReportNumberedList(items: report.recommendedNextSteps.map(\.text))
                    }

                    ReportSectionCard(number: 7, title: "Recommended Analytical Methods", systemImage: "testtube.2") {
                        VStack(spacing: 12) {
                            ForEach(Array(report.recommendedAnalyticalMethods.enumerated()), id: \.element.id) { index, method in
                                ReportAnalyticalMethodRow(index: index + 1, method: method)
                            }
                        }
                    }

                    ReportSectionCard(number: 8, title: "Confidence", systemImage: "gauge.with.dots.needle.50percent") {
                        ReportConfidenceView(confidence: report.confidence)
                    }

                    ReportDetailDisclosure(details: report.details, isExpanded: $showsDetails)
                }
                .padding(.horizontal)

                Text("AI field screening supports prioritization only. Confirm mineral identity and grade with representative sampling and qualified laboratory analysis.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal)
            }
            .padding(.bottom, 28)
        }
        .background(Color(.systemGroupedBackground))
        .navigationBarTitleDisplayMode(.inline)
    }

    private var reportSubtitle: String {
        var values = [report.source]
        if let sampleNumber = report.sampleNumber, !sampleNumber.isEmpty {
            values.append("Sample \(sampleNumber)")
        }
        if let createdAt = report.createdAt {
            values.append(createdAt.formatted(date: .abbreviated, time: .shortened))
        }
        return values.joined(separator: " • ")
    }
}

private struct ReportAtAGlanceCard: View {
    let report: AIReport

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("30-second read")
                        .font(.headline)
                    Text(report.summary.first ?? "Review the structured report below.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                ReportLevelBadge(level: report.economicPotential.level)
            }

            Divider()

            HStack {
                Label("Overall confidence", systemImage: "gauge.with.dots.needle.50percent")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                Spacer()

                Text(report.confidence.overall, format: .percent.precision(.fractionLength(0)))
                    .font(.subheadline.monospacedDigit().weight(.bold))
                    .foregroundStyle(.teal)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.teal.opacity(0.09), in: RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(Color.teal.opacity(0.18))
        }
    }
}

private struct ReportSectionCard<Content: View>: View {
    let number: Int
    let title: String
    let systemImage: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 9) {
                Text("\(number)")
                    .font(.caption.monospacedDigit().bold())
                    .foregroundStyle(.white)
                    .frame(width: 24, height: 24)
                    .background(Color.teal, in: Circle())

                Label(title, systemImage: systemImage)
                    .font(.headline)
            }

            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct ReportNumberedList: View {
    let items: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                HStack(alignment: .top, spacing: 9) {
                    Text("\(index + 1).")
                        .font(.subheadline.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.teal)
                        .frame(width: 22, alignment: .trailing)

                    Text(item)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 0)
                }
            }
        }
    }
}

private struct ReportMineralRow: View {
    let mineral: AIReportMineral

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(mineral.name)
                    .font(.subheadline.weight(.semibold))

                Spacer()

                Text(likelihoodLabel)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(likelihoodColor)
            }

            ProgressView(value: mineral.likelihood)
                .tint(likelihoodColor)

            Text(mineral.basis)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var likelihoodLabel: String {
        let label: String
        switch mineral.likelihood {
        case 0.72...: label = "Likely"
        case 0.45...: label = "Possible"
        default: label = "Low confidence"
        }
        return "\(label) • \(mineral.likelihood.formatted(.percent.precision(.fractionLength(0))))"
    }

    private var likelihoodColor: Color {
        switch mineral.likelihood {
        case 0.72...: return .teal
        case 0.45...: return .orange
        default: return .secondary
        }
    }
}

private struct ReportEconomicPotentialView: View {
    let potential: AIReportEconomicPotential

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Field priority")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                ReportLevelBadge(level: potential.level)
            }

            Text(potential.rationale)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)

            if let depositType = potential.possibleDepositType {
                Label(depositType, systemImage: "questionmark.diamond")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct ReportLevelBadge: View {
    let level: AIReportEconomicPotential.Level

    var body: some View {
        Text(level.rawValue)
            .font(.caption.weight(.bold))
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(color.opacity(0.12), in: Capsule())
    }

    private var color: Color {
        switch level {
        case .low: return .secondary
        case .medium: return .orange
        case .high: return .red
        case .uncertain: return .indigo
        }
    }
}

private struct ReportAnalyticalMethodRow: View {
    let index: Int
    let method: AIReportAnalyticalMethod

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(index)")
                .font(.caption.monospacedDigit().bold())
                .foregroundStyle(.teal)
                .frame(width: 22, height: 22)
                .background(Color.teal.opacity(0.12), in: Circle())

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(method.name)
                        .font(.subheadline.weight(.semibold))

                    Spacer(minLength: 8)

                    Text(method.priority)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.teal)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color.teal.opacity(0.1), in: Capsule())
                }

                Text(method.reason)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct ReportConfidenceView: View {
    let confidence: AIReportConfidence

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("Overall")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text(confidence.overall, format: .percent.precision(.fractionLength(0)))
                    .font(.title3.monospacedDigit().bold())
                    .foregroundStyle(.teal)
            }

            ProgressView(value: confidence.overall)
                .tint(.teal)

            Divider()

            ForEach(confidence.metrics) { metric in
                HStack(spacing: 10) {
                    Text(metric.label)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: 116, alignment: .leading)

                    ProgressView(value: metric.value)
                        .tint(.teal)

                    Text(metric.value, format: .percent.precision(.fractionLength(0)))
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .frame(width: 38, alignment: .trailing)
                }
            }
        }
    }
}

private struct ReportDetailDisclosure: View {
    let details: AIReportDetails
    @Binding var isExpanded: Bool

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: 14) {
                if !details.captureContext.isEmpty {
                    detailGroup(title: "Capture context", items: details.captureContext.map { "\($0.label): \($0.value)" })
                }
                if !details.evidence.isEmpty {
                    detailGroup(title: "Source evidence", items: details.evidence)
                }
                if !details.limitations.isEmpty {
                    detailGroup(title: "Limitations", items: details.limitations)
                }
            }
            .padding(.top, 12)
        } label: {
            Label("Evidence & limitations", systemImage: "chevron.down.circle")
                .font(.headline)
        }
        .padding(16)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }

    private func detailGroup(title: String, items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.subheadline.weight(.semibold))

            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .top, spacing: 7) {
                    Circle()
                        .fill(Color.secondary)
                        .frame(width: 4, height: 4)
                        .padding(.top, 6)
                    Text(item)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

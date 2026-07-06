import SwiftUI

struct SettingsView: View {
    var body: some View {
        List {
            Section("Field Workspace") {
                SettingsRow(title: "AI Field Geologist", subtitle: "Demo workspace", systemImage: "person.crop.circle")
            }

            Section("Scan Defaults") {
                SettingsRow(title: "Magnification", subtitle: "50X", systemImage: "scope")
                SettingsRow(title: "Lighting", subtitle: "LED", systemImage: "lightbulb")
                SettingsRow(title: "Device", subtitle: "iPhone microscope rig", systemImage: "iphone")
            }

            Section("Field Summary") {
                SettingsRow(title: "Export Format", subtitle: "PDF metadata stub", systemImage: "doc.richtext")
                SettingsRow(title: "Units", subtitle: "Metric", systemImage: "ruler")
            }
        }
        .navigationTitle("Field Setup")
    }
}

private struct SettingsRow: View {
    let title: String
    let subtitle: String
    let systemImage: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .foregroundStyle(.teal)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

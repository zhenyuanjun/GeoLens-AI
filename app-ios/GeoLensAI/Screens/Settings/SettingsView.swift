import SwiftUI

struct SettingsView: View {
    var body: some View {
        List {
            Section("Workspace") {
                SettingsRow(title: "GeoLens AI", subtitle: "Field sample analysis", systemImage: "mountain.2")
            }

            Section("Photo Defaults") {
                SettingsRow(title: "Microscope magnification", subtitle: "200×", systemImage: "scope")
                SettingsRow(title: "Lighting", subtitle: "Even LED lighting", systemImage: "lightbulb")
                SettingsRow(title: "Device", subtitle: "iPhone camera or microscope", systemImage: "iphone")
            }

            Section("Measurements") {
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

import SwiftUI

struct NewSampleView: View {
    @State private var sampleNumber = ""
    @State private var project = "El Capitan"
    @State private var mineName = ""
    @State private var collector = ""
    @State private var sampleType = "Ore"
    @State private var notes = ""
    @State private var showSaved = false

    private let projects = ["El Capitan", "Pilot Campaign", "North Ridge"]
    private let sampleTypes = ["Ore", "Rock", "Core", "Gravel", "Unknown"]

    var body: some View {
        Form {
            Section {
                TextField("Sample number", text: $sampleNumber)
                    .textInputAutocapitalization(.characters)

                Picker("Project", selection: $project) {
                    ForEach(projects, id: \.self) { project in
                        Text(project)
                    }
                }

                TextField("Mine name", text: $mineName)
                TextField("Collector", text: $collector)

                Picker("Sample type", selection: $sampleType) {
                    ForEach(sampleTypes, id: \.self) { type in
                        Text(type)
                    }
                }
            } header: {
                Text("Sample")
            }

            Section("Notes") {
                TextEditor(text: $notes)
                    .frame(minHeight: 120)
            }

            Section {
                PrimaryButton(title: "Save Draft", systemImage: "tray.and.arrow.down") {
                    showSaved = true
                }
            }
        }
        .navigationTitle("New Sample")
        .alert("Draft saved", isPresented: $showSaved) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("This scaffold uses local mock data.")
        }
    }
}

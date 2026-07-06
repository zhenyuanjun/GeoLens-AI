import SwiftUI

struct NewSampleView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var environment: AppEnvironment
    @EnvironmentObject private var scanSessionStore: ScanSessionStore
    @EnvironmentObject private var saveSampleDraftStore: SaveSampleDraftStore

    @StateObject private var projectPickerViewModel = ProjectPickerViewModel()
    @StateObject private var submissionViewModel = SaveSampleSubmissionViewModel()
    @State private var showReady = false

    private let sampleTypes = ["Ore", "Rock", "Core", "Gravel", "Unknown"]

    var body: some View {
        Form {
            Section("Local Draft") {
                SaveDraftStatusPanel(status: saveSampleDraftStore.status)
            }

            linkedScanSection

            Section {
                Label("Convert an AI field read into a saved local sample draft.", systemImage: "tray.and.arrow.down")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                TextField("Sample number", text: $saveSampleDraftStore.draft.sampleNumber)
                    .textInputAutocapitalization(.characters)

                if let error = saveSampleDraftStore.validationErrors[.sampleNumber] {
                    SaveValidationError(message: error)
                }

                projectPicker

                if let error = saveSampleDraftStore.validationErrors[.project] {
                    SaveValidationError(message: error)
                }

                TextField("Mine name", text: $saveSampleDraftStore.draft.mineName)
                TextField("Collector", text: $saveSampleDraftStore.draft.collectorName)

                Picker("Sample type", selection: $saveSampleDraftStore.draft.sampleType) {
                    Text("Select type").tag("")
                    ForEach(sampleTypes, id: \.self) { type in
                        Text(type).tag(type)
                    }
                }

                if let error = saveSampleDraftStore.validationErrors[.sampleType] {
                    SaveValidationError(message: error)
                }
            } header: {
                Text("Save Sample")
            }

            if let linkedScanSession = saveSampleDraftStore.draft.linkedScanSession {
                Section("AI Field Read") {
                    Text(linkedScanSession.aiFieldReadSummary)
                        .font(.subheadline)

                    SaveDraftRow(label: "Recommended next step", value: linkedScanSession.recommendedNextStep)
                    SaveDraftRow(label: "Confidence", value: "\(Int(linkedScanSession.confidence * 100))%")
                }
            }

            Section("Notes") {
                TextEditor(text: $saveSampleDraftStore.draft.notes)
                    .frame(minHeight: 120)
            }

            reviewSection
            submissionSection

            Section("Actions") {
                PrimaryButton(title: "Review Payload Preview", systemImage: "doc.text.magnifyingglass") {
                    _ = saveSampleDraftStore.beginReview()
                    submissionViewModel.reset()
                }

                Button {
                    if saveSampleDraftStore.confirmReady() {
                        showReady = true
                    }
                } label: {
                    Label("Confirm Ready", systemImage: "checkmark.seal")
                }
                .disabled(saveSampleDraftStore.payloadPreview == nil)

                Button {
                    Task {
                        await submitReadyDraft()
                    }
                } label: {
                    Label("Confirm & Save", systemImage: "square.and.arrow.down")
                }
                .disabled(!canSubmit || isSubmitting)

                Button {
                    saveSampleDraftStore.editDraft()
                    submissionViewModel.reset()
                } label: {
                    Label("Edit Draft", systemImage: "pencil")
                }

                Button {
                    saveSampleDraftStore.retryFromScanSession(scanSessionStore.readySession)
                } label: {
                    Label("Reload from Active Scan", systemImage: "arrow.clockwise")
                }
                .disabled(scanSessionStore.readySession == nil)

                Button(role: .destructive) {
                    saveSampleDraftStore.clearDraft()
                } label: {
                    Label("Clear Local Draft", systemImage: "trash")
                }

                Button(role: .cancel) {
                    saveSampleDraftStore.cancelEditing()
                    dismiss()
                } label: {
                    Label("Cancel Editing", systemImage: "xmark.circle")
                }
            }
        }
        .navigationTitle("Save Sample")
        .onAppear {
            saveSampleDraftStore.seed(from: scanSessionStore.readySession)
            resolveDraftProjectIfNeeded()
        }
        .task {
            await loadProjectsIfNeeded()
        }
        .onChange(of: scanSessionStore.readySession?.scanID) { _, _ in
            saveSampleDraftStore.seed(from: scanSessionStore.readySession)
            resolveDraftProjectIfNeeded()
        }
        .onChange(of: saveSampleDraftStore.draft) { _, _ in
            saveSampleDraftStore.markEditing()
            submissionViewModel.reset()
        }
        .onChange(of: saveSampleDraftStore.draft.projectID) { _, projectID in
            updateSelectedProjectName(projectID: projectID)
        }
        .onChange(of: saveSampleDraftStore.draft.projectName) { _, _ in
            resolveDraftProjectIfNeeded()
        }
        .alert("Draft marked ready", isPresented: $showReady) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("This is ready for future POST /samples wiring. No backend record was created.")
        }
    }

    @ViewBuilder
    private var projectPicker: some View {
        switch projectPickerViewModel.state {
        case .idle, .loading:
            HStack(spacing: 10) {
                ProgressView()
                Text("Loading projects")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        case .loaded(let projects):
            Picker("Project", selection: $saveSampleDraftStore.draft.projectID) {
                Text("Select project").tag(UUID?.none)
                ForEach(projects) { project in
                    Text(project.name).tag(Optional(project.id))
                }
            }
        case .empty:
            Label("No projects available. Create or sync a project before reviewing.", systemImage: "folder.badge.questionmark")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        case .failed(let message):
            VStack(alignment: .leading, spacing: 8) {
                SaveValidationError(message: "Could not load projects: \(message)")

                Button {
                    Task {
                        await projectPickerViewModel.loadProjects(repository: environment.repository)
                        resolveDraftProjectIfNeeded()
                    }
                } label: {
                    Label("Retry projects", systemImage: "arrow.clockwise")
                }
            }
        }
    }

    @ViewBuilder
    private var linkedScanSection: some View {
        if let linkedScanSession = saveSampleDraftStore.draft.linkedScanSession {
            Section("Linked Scan Session") {
                SaveDraftRow(label: "Scan ID", value: String(linkedScanSession.scanID.uuidString.prefix(8)))
                SaveDraftRow(label: "Captured", value: linkedScanSession.capturedAt.formatted(date: .abbreviated, time: .shortened))
                SaveDraftRow(label: "Type", value: "\(linkedScanSession.scanType) / \(linkedScanSession.photoType)")
                SaveDraftRow(label: "Source", value: linkedScanSession.source)
            }
        } else {
            Section("Linked Scan Session") {
                Label("No scan session linked", systemImage: "viewfinder")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                if scanSessionStore.readySession != nil {
                    Button {
                        saveSampleDraftStore.retryFromScanSession(scanSessionStore.readySession)
                    } label: {
                        Label("Use Active Scan", systemImage: "link")
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var reviewSection: some View {
        Section("Review / Confirmation") {
            if let preview = saveSampleDraftStore.payloadPreview {
                SaveDraftRow(label: "Draft summary", value: draftSummary)

                if let linkedScanSession = saveSampleDraftStore.draft.linkedScanSession {
                    SaveDraftRow(label: "Linked scan", value: "\(String(linkedScanSession.scanID.uuidString.prefix(8))) • \(linkedScanSession.scanType)")
                    SaveDraftRow(label: "AI field read", value: linkedScanSession.aiFieldReadSummary)
                    SaveDraftRow(label: "Recommended next step", value: linkedScanSession.recommendedNextStep)
                }

                SaveDraftRow(label: "Future endpoint", value: "\(preview.method) \(preview.path)")
                Text("Payload preview")
                    .font(.subheadline.weight(.semibold))

                ForEach(preview.fields) { field in
                    PayloadPreviewRow(field: field)
                }

                Text("This preview mirrors the future create request shape. It is not submitted in this scaffold.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Label("Review is available after required fields pass local validation.", systemImage: "doc.text.magnifyingglass")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var submissionSection: some View {
        Section("Create Sample") {
            switch submissionViewModel.state {
            case .idle:
                Label("Confirm ready, then save this preview through the repository.", systemImage: "square.and.arrow.down")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            case .submitting:
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Creating sample")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            case .succeeded(let sample):
                SaveDraftRow(label: "Created sample", value: "\(sample.sampleNumber) • \(sample.id.uuidString)")

                NavigationLink {
                    SampleDetailView(sample: SamplePreview(dto: sample, fallback: MockData.samples.first))
                } label: {
                    Label("Open Sample Detail", systemImage: "tray.full")
                }
            case .failed(let message):
                SaveValidationError(message: message)

                Button {
                    Task {
                        await submitReadyDraft()
                    }
                } label: {
                    Label("Retry create", systemImage: "arrow.clockwise")
                }
                .disabled(!canSubmit || isSubmitting)
            }
        }
    }

    private var draftSummary: String {
        let number = saveSampleDraftStore.draft.sampleNumber.isEmpty ? "No number" : saveSampleDraftStore.draft.sampleNumber
        let type = saveSampleDraftStore.draft.sampleType.isEmpty ? "No type" : saveSampleDraftStore.draft.sampleType
        let project = saveSampleDraftStore.draft.projectName.isEmpty ? "No project selected" : saveSampleDraftStore.draft.projectName
        return "\(number) • \(type) • \(project)"
    }

    private var canSubmit: Bool {
        guard saveSampleDraftStore.payloadPreview != nil else {
            return false
        }

        guard case .ready = saveSampleDraftStore.status else {
            return false
        }

        return true
    }

    private var isSubmitting: Bool {
        if case .submitting = submissionViewModel.state {
            return true
        }

        return false
    }

    private func submitReadyDraft() async {
        await submissionViewModel.submit(
            draftStore: saveSampleDraftStore,
            repository: environment.repository
        )

        if submissionViewModel.createdSample != nil {
            scanSessionStore.markSampleDraftLinked()
        }
    }

    private func loadProjectsIfNeeded() async {
        if case .idle = projectPickerViewModel.state {
            await projectPickerViewModel.loadProjects(repository: environment.repository)
            resolveDraftProjectIfNeeded()
        }
    }

    private func resolveDraftProjectIfNeeded() {
        guard saveSampleDraftStore.draft.projectID == nil,
              !saveSampleDraftStore.draft.projectName.isEmpty,
              let project = projectPickerViewModel.projects.first(where: { $0.name == saveSampleDraftStore.draft.projectName }) else {
            return
        }

        saveSampleDraftStore.draft.projectID = project.id
    }

    private func updateSelectedProjectName(projectID: UUID?) {
        guard let projectID else {
            saveSampleDraftStore.draft.projectName = ""
            return
        }

        guard let project = projectPickerViewModel.projects.first(where: { $0.id == projectID }) else {
            return
        }

        saveSampleDraftStore.draft.projectName = project.name
    }
}

private struct SaveDraftStatusPanel: View {
    let status: SaveSampleDraftStatus

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: systemImage)
                .foregroundStyle(tint)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline.weight(.semibold))

                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var title: String {
        switch status {
        case .empty:
            return "Empty"
        case .editing:
            return "Editing"
        case .review:
            return "Review"
        case .ready:
            return "Ready"
        case .error:
            return "Needs attention"
        }
    }

    private var message: String {
        switch status {
        case .empty:
            return "Start from a scan or enter sample details manually."
        case .editing:
            return "Draft changes are local and have not been sent to the backend."
        case .review:
            return "Payload preview is ready for confirmation."
        case .ready:
            return "Draft is confirmed ready for future backend submit."
        case .error(let message):
            return message
        }
    }

    private var systemImage: String {
        switch status {
        case .empty:
            return "tray"
        case .editing:
            return "pencil"
        case .review:
            return "doc.text.magnifyingglass"
        case .ready:
            return "checkmark.seal.fill"
        case .error:
            return "exclamationmark.triangle"
        }
    }

    private var tint: Color {
        switch status {
        case .empty:
            return .secondary
        case .editing:
            return .teal
        case .review:
            return .indigo
        case .ready:
            return .green
        case .error:
            return .orange
        }
    }
}

private struct SaveDraftRow: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)

            Text(value)
                .font(.subheadline)
        }
    }
}

private struct SaveValidationError: View {
    let message: String

    var body: some View {
        Label(message, systemImage: "exclamationmark.circle")
            .font(.caption)
            .foregroundStyle(.orange)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct PayloadPreviewRow: View {
    let field: SaveSamplePayloadField

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(field.key)
                    .font(.caption.monospaced().weight(.semibold))

                if field.isRequired {
                    Text("required")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.orange, in: Capsule())
                }
            }

            Text(field.value)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 4)
    }
}

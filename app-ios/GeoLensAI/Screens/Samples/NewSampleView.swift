import SwiftUI

struct NewSampleView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var environment: AppEnvironment
    @EnvironmentObject private var navigation: AppNavigation
    @EnvironmentObject private var scanSessionStore: ScanSessionStore
    @EnvironmentObject private var saveSampleDraftStore: SaveSampleDraftStore

    @StateObject private var projectPickerViewModel = ProjectPickerViewModel()
    @StateObject private var submissionViewModel = SaveSampleSubmissionViewModel()
    @State private var createdSamplePreview: SamplePreview?
    @State private var submissionValidationMessage: String?

    private let sampleTypes = ["Ore", "Rock", "Core", "Gravel", "Unknown"]

    var body: some View {
        Form {
            Section("Field Record") {
                SaveDraftStatusPanel(status: saveSampleDraftStore.status)
            }

            linkedScanSection

            Section {
                Label("Confirm the details below, then save this sample.", systemImage: "tray.and.arrow.down")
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

                TextField("Mine name (optional)", text: $saveSampleDraftStore.draft.mineName)
                TextField("Collector (optional)", text: $saveSampleDraftStore.draft.collectorName)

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
            } footer: {
                Text("Required: sample number, project, and sample type.")
            }

            if let linkedScanSession = saveSampleDraftStore.draft.linkedScanSession {
                Section("Analysis Summary") {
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

            fieldPreviewSection

            nextStepSection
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
            submissionValidationMessage = nil

            if case .failed = submissionViewModel.state {
                submissionViewModel.reset()
            }
        }
        .onChange(of: saveSampleDraftStore.draft.projectID) { _, projectID in
            updateSelectedProjectName(projectID: projectID)
        }
        .onChange(of: saveSampleDraftStore.draft.projectName) { _, _ in
            resolveDraftProjectIfNeeded()
        }
    }

    @ViewBuilder
    private var nextStepSection: some View {
        Section("Save") {
            switch submissionViewModel.state {
            case .idle:
                if let submissionValidationMessage {
                    SaveValidationError(message: submissionValidationMessage)
                }

                saveSampleButton

                Text("Your photo, notes, and analysis will be saved with this sample.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            case .submitting:
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Saving sample")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            case .succeeded:
                if let createdSamplePreview {
                    SampleSaveCompletionPanel(
                        sample: createdSamplePreview,
                        openSample: {
                            navigation.openSample(createdSamplePreview)
                        },
                        openSamples: {
                            navigation.selectedTab = .samples
                        }
                    )
                } else {
                    Label("Sample saved successfully.", systemImage: "checkmark.seal.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.green)
                }
            case .failed(let failure):
                SaveValidationError(message: failure.displayMessage)

                PrimaryButton(title: failure.primaryActionTitle, systemImage: "arrow.clockwise") {
                    Task {
                        await keepSample()
                    }
                }

                Button {
                    dismiss()
                } label: {
                    Label("Back to Analysis", systemImage: "chevron.backward")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private var saveSampleButton: some View {
        PrimaryButton(title: "Save Sample", systemImage: "checkmark.seal") {
            debugSubmission("Save Sample tapped")

            Task {
                await keepSample()
            }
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
            VStack(alignment: .leading, spacing: 8) {
                Label("No projects are available yet. Try again, or ask your workspace owner to add one.", systemImage: "folder.badge.questionmark")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Button {
                    Task {
                        await projectPickerViewModel.loadProjects(repository: environment.repository)
                        resolveDraftProjectIfNeeded()
                    }
                } label: {
                    Label("Try Again", systemImage: "arrow.clockwise")
                }
            }
        case .failed(let failure):
            VStack(alignment: .leading, spacing: 8) {
                SaveValidationError(message: failure.displayMessage)

                Button {
                    Task {
                        await projectPickerViewModel.loadProjects(repository: environment.repository)
                        resolveDraftProjectIfNeeded()
                    }
                } label: {
                    Label("Try Again", systemImage: "arrow.clockwise")
                }
            }
        }
    }

    @ViewBuilder
    private var linkedScanSection: some View {
        if let linkedScanSession = saveSampleDraftStore.draft.linkedScanSession {
            Section("Captured Photo") {
                SaveDraftRow(label: "Captured", value: linkedScanSession.capturedAt.formatted(date: .abbreviated, time: .shortened))
                SaveDraftRow(label: "Photo type", value: linkedScanSession.photoType.capitalized)
                SaveDraftRow(label: "Source", value: linkedScanSession.source)
            }
        } else {
            Section("Captured Photo") {
                Label("No captured photo linked", systemImage: "viewfinder")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                if scanSessionStore.readySession != nil {
                    Button {
                        saveSampleDraftStore.retryFromScanSession(scanSessionStore.readySession)
                    } label: {
                        Label("Use Current Photo", systemImage: "link")
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var fieldPreviewSection: some View {
        Section("Save Preview") {
            if let preview = saveSampleDraftStore.payloadPreview {
                SaveDraftRow(label: "Sample summary", value: draftSummary)

                if let linkedScanSession = saveSampleDraftStore.draft.linkedScanSession {
                    SaveDraftRow(label: "Photo", value: linkedScanSession.photoType.capitalized)
                    SaveDraftRow(label: "Recommended next step", value: linkedScanSession.recommendedNextStep)
                }

                SaveDraftRow(label: "Project", value: preview.projectDisplayName)

                Text("Your photo and analysis will be saved with this sample.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Label("Complete the required fields to save this sample.", systemImage: "doc.text.magnifyingglass")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var draftSummary: String {
        let number = saveSampleDraftStore.draft.sampleNumber.isEmpty ? "No number" : saveSampleDraftStore.draft.sampleNumber
        let type = saveSampleDraftStore.draft.sampleType.isEmpty ? "No type" : saveSampleDraftStore.draft.sampleType
        let project = saveSampleDraftStore.draft.projectName.isEmpty ? "No project selected" : saveSampleDraftStore.draft.projectName
        return "\(number) • \(type) • \(project)"
    }

    private func loadProjectsIfNeeded() async {
        if case .idle = projectPickerViewModel.state {
            await projectPickerViewModel.loadProjects(repository: environment.repository)
            resolveDraftProjectIfNeeded()
        }
    }

    private func resolveDraftProjectIfNeeded() {
        guard saveSampleDraftStore.draft.projectID == nil else {
            return
        }

        let projects = projectPickerViewModel.projects
        let draftProjectName = saveSampleDraftStore.draft.projectName
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let namedProject = projects.first {
            $0.name.compare(draftProjectName, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }

        guard let project = namedProject ?? (projects.count == 1 ? projects[0] : nil) else {
            if !projects.isEmpty {
                debugSubmission("Project selection is required; the scan project did not match any of the \(projects.count) backend projects")
            }
            return
        }

        if namedProject == nil {
            debugSubmission("Selected the only available backend project for this scan")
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

    private func keepSample() async {
        if case .submitting = submissionViewModel.state {
            debugSubmission("Ignoring duplicate tap while submission is in progress")
            return
        }

        if case .succeeded = submissionViewModel.state {
            debugSubmission("Sample is already saved; opening Sample Detail")
            if let createdSamplePreview {
                navigation.openSample(createdSamplePreview)
            }
            return
        }

        guard saveSampleDraftStore.confirmReady() else {
            let message = currentValidationMessage
            submissionValidationMessage = message
            debugSubmission("Submission blocked by validation: \(message)")
            return
        }

        submissionValidationMessage = nil
        debugSubmission("Validation passed; calling SaveSampleSubmissionViewModel.submit()")

        await submissionViewModel.submit(
            draftStore: saveSampleDraftStore,
            repository: environment.repository
        )

        guard let createdSample = submissionViewModel.createdSample else {
            debugSubmission("Submission finished without a created sample; state: \(String(describing: submissionViewModel.state))")
            return
        }

        debugSubmission("Submission succeeded for sample \(createdSample.id.uuidString); opening Sample Detail")
        completeSave(createdSample)
    }

    private var currentValidationMessage: String {
        var messages: [String] = []

        if saveSampleDraftStore.validationErrors[.project] != nil {
            switch projectPickerViewModel.state {
            case .idle, .loading:
                messages.append("Projects are still loading. Wait for a project to become available, then try again.")
            case .empty:
                messages.append("No projects are available yet. Try again, or ask your workspace owner to add one.")
            case .failed(let failure):
                messages.append(failure.displayMessage)
            case .loaded:
                messages.append("Select a project before saving this sample.")
            }
        }

        let remainingFields: [SaveSampleDraftField] = [.sampleNumber, .sampleType]
        messages.append(contentsOf: remainingFields.compactMap { saveSampleDraftStore.validationErrors[$0] })

        return messages.isEmpty
            ? "Complete the required fields before saving this sample."
            : messages.joined(separator: " ")
    }

    private func debugSubmission(_ message: String) {
        #if DEBUG
        print("[GeoLensAI][SaveSample] \(message)")
        #endif
    }

    private func completeSave(_ sample: SampleDTO) {
        let preview = samplePreview(for: sample)
        createdSamplePreview = preview
        scanSessionStore.markSampleDraftLinked()
        linkCurrentObservation(to: sample.id)
        navigation.openSample(preview)
    }

    private func linkCurrentObservation(to sampleID: UUID) {
        guard let imageID = saveSampleDraftStore.draft.linkedScanSession?.storedImage?.id else {
            return
        }

        _ = try? environment.fieldObservationStore.linkObservation(imageID: imageID, sampleID: sampleID)
    }

    private func samplePreview(for sample: SampleDTO) -> SamplePreview {
        let draft = saveSampleDraftStore.draft
        let linkedScanSession = draft.linkedScanSession
        let fallback = SamplePreview(
            id: sample.id,
            sampleNumber: sample.sampleNumber,
            project: draft.projectName.isEmpty ? "Project \(sample.projectID.uuidString.prefix(8))" : draft.projectName,
            mineName: draft.mineName.isEmpty ? "Unknown mine" : draft.mineName,
            collector: draft.collectorName.isEmpty ? "Unassigned" : draft.collectorName,
            sampleType: draft.sampleType.isEmpty ? "Unknown" : draft.sampleType,
            status: sample.status.capitalized,
            location: "Location not recorded",
            notes: draft.notes.isEmpty ? "No field notes recorded." : draft.notes,
            texture: linkedScanSession?.aiFieldReadSummary ?? "AI analysis saved with sample.",
            grainSize: "Pending",
            recommendation: linkedScanSession?.recommendedNextStep ?? "Review saved sample.",
            economicPotential: "Pending",
            confidence: linkedScanSession?.confidence ?? 0,
            minerals: [],
            representativeImage: linkedScanSession?.storedImage.map(RepresentativeImage.init(storedImage:))
        )

        return SamplePreview(dto: sample, fallback: fallback)
    }
}

private struct SampleSaveCompletionPanel: View {
    let sample: SamplePreview
    let openSample: () -> Void
    let openSamples: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Sample saved successfully.", systemImage: "checkmark.seal.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.green)

            Text("\(sample.sampleNumber) is now available in Saved Samples.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Button(action: openSample) {
                Label("Open Sample", systemImage: "tray.full")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .tint(.teal)

            Button(action: openSamples) {
                Label("Back to Samples", systemImage: "list.bullet")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.bordered)
            .tint(.teal)
        }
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
            return "Not started"
        case .editing:
            return "Details in progress"
        case .review:
            return "Ready to save"
        case .ready:
            return "Ready to save"
        case .error:
            return "Needs attention"
        }
    }

    private var message: String {
        switch status {
        case .empty:
            return "Start from a captured photo or enter sample details manually."
        case .editing:
            return "Complete the required details before saving."
        case .review:
            return "The required details are complete."
        case .ready:
            return "The required details are complete."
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

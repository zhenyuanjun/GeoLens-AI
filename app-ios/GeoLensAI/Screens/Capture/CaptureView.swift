import PhotosUI
import SwiftUI
import UIKit

struct CaptureView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @EnvironmentObject private var navigation: AppNavigation
    @EnvironmentObject private var scanSessionStore: ScanSessionStore

    @StateObject private var captureViewModel = CaptureViewModel()
    @State private var selectedCaptureMode: CaptureMode = .rock
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var showClearPhotoConfirmation = false

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                PageHeader(
                    title: "Scan",
                    subtitle: "Take or choose a clear sample photo",
                    systemImage: "viewfinder"
                )

                VStack(spacing: 14) {
                    if captureViewModel.phase != .reviewing {
                        ScanFlowIndicator()
                        scanSessionStatus
                    }

                    capturePreview

                    if captureViewModel.phase != .reviewing {
                        captureSettingsMenu
                        CaptureQualityCue(captureMode: selectedCaptureMode)
                    }

                    captureActions

                    if captureViewModel.fieldObservation != nil {
                        observationEditor
                    }

                    if scanSessionStore.hasSession {
                        Button {
                            showClearPhotoConfirmation = true
                        } label: {
                            Label("Clear Current Photo", systemImage: "xmark.circle")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(.horizontal)
            }
            .padding(.bottom, 24)
        }
        .background(Color(.systemGroupedBackground))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            captureViewModel.configureIfNeeded(
                provider: environment.makeCaptureProvider(),
                imageStorageService: environment.imageStorageService,
                fieldObservationStore: environment.fieldObservationStore
            )
            await captureViewModel.startPreview()
        }
        .onDisappear {
            captureViewModel.stopPreview()
        }
        .onChange(of: selectedPhotoItem) { _, item in
            guard let item else {
                return
            }

            Task {
                await importPhoto(item)
                selectedPhotoItem = nil
            }
        }
        .confirmationDialog(
            "Clear Current Photo?",
            isPresented: $showClearPhotoConfirmation,
            titleVisibility: .visible
        ) {
            Button("Clear Photo", role: .destructive) {
                scanSessionStore.cancelSession()
                Task {
                    await captureViewModel.retake()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes the current photo, analysis, and unsaved notes so you can start again.")
        }
    }

    @ViewBuilder
    private var capturePreview: some View {
        ZStack {
            Color.black

            if let capturedImage = captureViewModel.capturedImage,
               let image = UIImage(data: capturedImage.imageData) {
                ZoomableImageView(image: image)
            } else if let previewSession = captureViewModel.previewSession {
                CameraPreviewView(session: previewSession)
            } else {
                CapturePlaceholder(
                    phase: captureViewModel.phase,
                    captureMode: environment.configuration.captureMode
                )
            }

            VStack {
                HStack(alignment: .top) {
                    Label(selectedCaptureMode.badgeTitle, systemImage: selectedCaptureMode.systemImage)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(.black.opacity(0.52), in: Capsule())
                        .foregroundStyle(.white)

                    Spacer()

                    CapturePhaseBadge(phase: captureViewModel.phase)
                }

                Spacer()
            }
            .padding(12)
        }
        .aspectRatio(3 / 4, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
        .overlay {
            RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius)
                .stroke(.white.opacity(0.08), lineWidth: 1)
        }
    }

    @ViewBuilder
    private var captureSettingsMenu: some View {
        Menu {
            ForEach(CaptureMode.allCases) { option in
                Button {
                    selectedCaptureMode = option
                } label: {
                    Label(option.title, systemImage: option.systemImage)
                }
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: selectedCaptureMode.systemImage)
                    .foregroundStyle(.teal)

                Text("Photo type: \(selectedCaptureMode.menuTitle)")
                    .font(.subheadline.weight(.semibold))

                Spacer()

                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
            }
            .padding(14)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var observationEditor: some View {
        SectionBlock(title: "Your Notes", systemImage: "eye") {
            TextEditor(text: Binding(
                get: {
                    captureViewModel.fieldObservation?.humanNotes ?? ""
                },
                set: { value in
                    captureViewModel.updateHumanNotes(value)
                }
            ))
            .frame(minHeight: 90)

            Text("Add anything you noticed in the field. These notes stay with the sample.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var captureActions: some View {
        if let session = scanSessionStore.readySession,
           captureViewModel.capturedImage == nil {
            PrimaryButton(
                title: session.aiAnalysisResult == nil ? "Analyze Photo" : "Review Analysis",
                systemImage: "sparkles"
            ) {
                navigation.selectedTab = .analysis
            }
        } else {
            switch captureViewModel.phase {
            case .starting, .capturing, .importing:
                SectionBlock(title: "Camera", systemImage: "clock") {
                    LoadingState(message: busyMessage)
                }
            case .reviewing:
                HStack(spacing: 12) {
                    Button {
                        Task {
                            scanSessionStore.cancelSession()
                            await captureViewModel.retake()
                        }
                    } label: {
                        Label("Retake Photo", systemImage: "arrow.counterclockwise")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(captureViewModel.phase.isBusy)

                    PrimaryButton(title: "Analyze Photo", systemImage: "sparkles") {
                        analyzeCapturedPhoto()
                    }
                    .disabled(captureViewModel.phase.isBusy)
                }
            case .failed(let failure):
                VStack(spacing: 10) {
                    PrimaryButton(title: failurePrimaryActionTitle(failure), systemImage: "arrow.clockwise") {
                        if failure.kind == .cameraPermissionDenied {
                            openAppSettings()
                        } else if failure.kind == .localStorageFailed,
                                  captureViewModel.storedImage != nil {
                            captureViewModel.retryLocalPreparation()
                        } else {
                            Task {
                                if captureViewModel.capturedImage == nil {
                                    await captureViewModel.startPreview()
                                } else {
                                    await captureViewModel.retake()
                                }
                            }
                        }
                    }

                    photoImportButton
                }
            case .idle, .previewing:
                VStack(spacing: 10) {
                    PrimaryButton(
                        title: "Capture Photo",
                        systemImage: "camera.viewfinder"
                    ) {
                        Task {
                            await captureViewModel.capturePhoto(captureMode: selectedCaptureMode)
                        }
                    }
                    .disabled(captureViewModel.phase.isBusy)

                    photoImportButton
                }
            }
        }
    }

    private var photoImportButton: some View {
        PhotosPicker(
            selection: $selectedPhotoItem,
            matching: .images,
            preferredItemEncoding: .compatible
        ) {
            Label("Choose from Photos", systemImage: "photo.on.rectangle")
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .disabled(captureViewModel.phase.isBusy)
    }

    @ViewBuilder
    private var scanSessionStatus: some View {
        switch scanSessionStore.status {
        case .empty:
            ScanStatusPanel(
                title: "Ready to capture",
                message: "Take or choose one photo, then analyze it before deciding whether to save.",
                systemImage: "viewfinder",
                tint: .secondary
            )
        case .loading:
            HStack(spacing: 10) {
                ProgressView()
                Text("Checking photo")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(14)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
        case .ready:
            if let session = scanSessionStore.readySession {
                ScanStatusPanel(
                    title: "A photo is ready",
                    message: readySessionMessage(session),
                    systemImage: "checkmark.seal",
                    tint: .teal
                )
            }
        case .error(let failure):
            VStack(alignment: .leading, spacing: 10) {
                ScanStatusPanel(
                    title: failure.title,
                    message: failure.displayMessage,
                    systemImage: "exclamationmark.triangle",
                    tint: .orange
                )

                PrimaryButton(title: "Try Again", systemImage: "arrow.clockwise") {
                    scanSessionStore.cancelSession()
                    Task {
                        await captureViewModel.startPreview()
                    }
                }
            }
        }
    }

    private func readySessionMessage(_ session: ScanSession) -> String {
        let nextStep = session.aiAnalysisResult == nil ? "Analyze this photo next" : "Review the analysis next"
        return "\(nextStep), or clear it to choose a different photo."
    }

    private var busyMessage: String {
        switch captureViewModel.phase {
        case .capturing:
            return "Capturing photo"
        case .importing:
            return "Importing photo"
        case .starting:
            return "Starting camera"
        case .idle, .previewing, .reviewing, .failed:
            return "Working"
        }
    }

    private func importPhoto(_ item: PhotosPickerItem) async {
        do {
            guard let data = try await withTimeout(seconds: 20, operation: {
                try await item.loadTransferable(type: Data.self)
            }) else {
                captureViewModel.markImportFailed(
                    AppFailure(kind: .unsupportedImage, context: .photoImport)
                )
                return
            }

            await captureViewModel.importPhoto(
                imageData: data,
                captureMode: selectedCaptureMode
            )
            if case .reviewing = captureViewModel.phase {
                scanSessionStore.cancelSession()
            }
        } catch is CancellationError {
            return
        } catch {
            captureViewModel.markImportFailed(error)
        }
    }

    private func failurePrimaryActionTitle(_ failure: AppFailure) -> String {
        if failure.kind == .cameraPermissionDenied {
            return failure.primaryActionTitle
        }

        if failure.kind == .localStorageFailed,
           captureViewModel.storedImage != nil {
            return "Try Again"
        }

        return captureViewModel.capturedImage == nil ? "Retry Camera" : "Retake Photo"
    }

    private func openAppSettings() {
        guard let settingsURL = URL(string: UIApplication.openSettingsURLString) else {
            return
        }

        UIApplication.shared.open(settingsURL)
    }

    private func analyzeCapturedPhoto() {
        guard let storedImage = captureViewModel.storedImage,
              let fieldObservation = captureViewModel.fieldObservation else {
            return
        }

        scanSessionStore.startCapturedScan(
            image: storedImage,
            fieldObservation: fieldObservation
        )
        navigation.selectedTab = .analysis
    }
}

private extension CaptureMode {
    var badgeTitle: String {
        switch self {
        case .microscope:
            return "Microscope 200x"
        case .rock, .macro:
            return title
        }
    }

    var menuTitle: String {
        switch self {
        case .microscope:
            return "Microscope • 200x"
        case .rock, .macro:
            return title
        }
    }

    var systemImage: String {
        switch self {
        case .rock:
            return "mountain.2"
        case .microscope:
            return "scope"
        case .macro:
            return "camera.macro"
        }
    }
}

private struct CaptureQualityCue: View {
    let captureMode: CaptureMode

    var body: some View {
        HStack(spacing: 8) {
            ForEach(cueItems, id: \.title) { item in
                Label(item.title, systemImage: item.systemImage)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    private var cueItems: [(title: String, systemImage: String)] {
        [
            ("Focus", "scope"),
            ("Even light", "sun.max"),
            (captureMode == .microscope ? "200x scale" : "Scale", "ruler")
        ]
    }
}

private struct ScanStatusPanel: View {
    let title: String
    let message: String
    let systemImage: String
    let tint: Color

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(tint)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
    }
}

private struct ScanFlowIndicator: View {
    private let steps = [
        ("Capture", "camera.viewfinder"),
        ("Analyze", "sparkles"),
        ("Decide", "checkmark.seal"),
        ("Save", "tray.and.arrow.down")
    ]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(steps, id: \.0) { step in
                VStack(spacing: 6) {
                    Image(systemName: step.1)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.teal)

                    Text(step.0)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
            }
        }
    }
}

private struct CaptureControl: View {
    let title: String
    let systemImage: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .foregroundStyle(isSelected ? .teal : .primary)
                .background(isSelected ? Color.teal.opacity(0.14) : Color(.secondarySystemBackground), in: Capsule())
                .overlay {
                    Capsule()
                        .stroke(isSelected ? Color.teal.opacity(0.6) : Color.clear, lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
    }
}

private struct CapturePlaceholder: View {
    let phase: CaptureFlowPhase
    let captureMode: AppCaptureMode

    var body: some View {
        VStack(spacing: 14) {
            if phase.isBusy {
                ProgressView()
                    .tint(.white)
                    .scaleEffect(1.2)
            } else {
                Image(systemName: iconName)
                    .font(.system(size: 54, weight: .light))
                    .foregroundStyle(.white.opacity(0.85))
            }

            Text(title)
                .font(.headline)
                .foregroundStyle(.white)

            Text(message)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.72))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
    }

    private var iconName: String {
        switch phase {
        case .failed:
            return "exclamationmark.triangle"
        case .reviewing:
            return "photo"
        case .idle, .starting, .previewing, .capturing, .importing:
            return "viewfinder"
        }
    }

    private var title: String {
        switch phase {
        case .failed(let failure):
            return failure.title
        case .starting:
            return "Starting camera"
        case .previewing where captureMode == .mock:
            return "Capture ready"
        case .capturing:
            return "Capturing photo"
        case .importing:
            return "Importing photo"
        case .reviewing:
            return "Review photo"
        case .idle, .previewing:
            return "Camera preview"
        }
    }

    private var message: String {
        switch phase {
        case .failed(let failure):
            return failure.displayMessage
        case .previewing where captureMode == .mock:
            return "Scroll down, then tap Capture Photo to review this sample image."
        case .starting:
            return "Preparing the camera session."
        case .capturing:
            return "Hold steady while the frame is captured."
        case .importing:
            return "Preparing the selected library photo for review."
        case .reviewing:
            return "Retake this photo or continue to analysis."
        case .idle, .previewing:
            return "Frame the rock or microscope image, then capture a photo."
        }
    }
}

private struct CapturePhaseBadge: View {
    let phase: CaptureFlowPhase

    var body: some View {
        Label(title, systemImage: systemImage)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(.black.opacity(0.52), in: Capsule())
            .foregroundStyle(.white)
    }

    private var title: String {
        switch phase {
        case .idle:
            return "Idle"
        case .starting:
            return "Starting"
        case .previewing:
            return "Live"
        case .capturing:
            return "Capture"
        case .importing:
            return "Import"
        case .reviewing:
            return "Review"
        case .failed:
            return "Issue"
        }
    }

    private var systemImage: String {
        switch phase {
        case .idle, .starting:
            return "viewfinder"
        case .previewing:
            return "dot.radiowaves.left.and.right"
        case .capturing:
            return "camera"
        case .importing:
            return "photo.on.rectangle"
        case .reviewing:
            return "photo"
        case .failed:
            return "exclamationmark.triangle"
        }
    }
}

private struct FlowActionRow: View {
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
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption.bold())
                .foregroundStyle(.tertiary)
        }
        .padding(16)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
    }
}

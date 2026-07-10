import AVFoundation
import Foundation
import UIKit

enum CaptureFlowPhase: Equatable {
    case idle
    case starting
    case previewing
    case capturing
    case importing
    case reviewing
    case failed(String)

    var isBusy: Bool {
        switch self {
        case .starting, .capturing, .importing:
            return true
        case .idle, .previewing, .reviewing, .failed:
            return false
        }
    }
}

enum PhotoLibraryImportError: LocalizedError {
    case invalidImageData
    case imageEncodingFailed

    var errorDescription: String? {
        switch self {
        case .invalidImageData:
            return "The selected photo could not be read as an image."
        case .imageEncodingFailed:
            return "The selected photo could not be prepared for storage."
        }
    }
}

@MainActor
final class CaptureViewModel: ObservableObject {
    @Published private(set) var phase: CaptureFlowPhase = .idle
    @Published private(set) var previewSession: AVCaptureSession?
    @Published private(set) var capturedImage: CapturedImage?
    @Published private(set) var storedImage: StoredCapturedImage?
    @Published private(set) var fieldObservation: FieldObservation?

    private var provider: (any CaptureProvider)?
    private var imageStorageService: ImageStorageService?
    private var fieldObservationStore: FieldObservationStore?

    func configureIfNeeded(
        provider: any CaptureProvider,
        imageStorageService: ImageStorageService,
        fieldObservationStore: FieldObservationStore
    ) {
        guard self.provider == nil else {
            return
        }

        self.provider = provider
        self.imageStorageService = imageStorageService
        self.fieldObservationStore = fieldObservationStore
    }

    func startPreview() async {
        guard let provider else {
            phase = .failed("Capture provider is not configured.")
            return
        }

        guard capturedImage == nil else {
            phase = .reviewing
            return
        }

        if case .previewing = phase {
            return
        }

        phase = .starting

        do {
            try await provider.start()
            previewSession = provider.previewSession
            phase = .previewing
        } catch {
            previewSession = provider.previewSession
            phase = .failed(error.localizedDescription)
        }
    }

    func importPhoto(imageData: Data, captureMode: CaptureMode) async {
        guard let imageStorageService else {
            phase = .failed("Image storage is not configured.")
            return
        }

        guard let fieldObservationStore else {
            phase = .failed("Field observation storage is not configured.")
            return
        }

        phase = .importing

        do {
            let preparedImage = try Self.prepareImportedImage(from: imageData)
            let importedAt = Date()
            let image = CapturedImage(
                capturedAt: importedAt,
                imageData: preparedImage.data,
                imageUTType: "public.jpeg",
                source: CapturedImageSource.photoLibrary.rawValue,
                pixelWidth: preparedImage.pixelWidth,
                pixelHeight: preparedImage.pixelHeight
            )
            let metadata = CaptureMetadata(
                captureMode: captureMode,
                timestamp: importedAt,
                deviceModel: "Photo Library",
                magnification: nil,
                orientation: "imported"
            )
            let storedImage = try imageStorageService.save(image, metadata: metadata)
            let observation = try fieldObservationStore.createObservation(for: storedImage)

            provider?.stop()
            previewSession = nil
            capturedImage = image
            self.storedImage = storedImage
            fieldObservation = observation
            phase = .reviewing
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    func markImportFailed(_ message: String) {
        phase = .failed(message)
    }

    func capturePhoto(captureMode: CaptureMode) async {
        guard let provider else {
            phase = .failed("Capture provider is not configured.")
            return
        }

        guard let imageStorageService else {
            phase = .failed("Image storage is not configured.")
            return
        }

        guard let fieldObservationStore else {
            phase = .failed("Field observation storage is not configured.")
            return
        }

        phase = .capturing

        do {
            let image = try await provider.capturePhoto()
            defer {
                provider.stop()
            }

            let metadata = CaptureMetadata.current(
                captureMode: captureMode,
                timestamp: image.capturedAt
            )
            let storedImage = try imageStorageService.save(image, metadata: metadata)
            let observation = try fieldObservationStore.createObservation(for: storedImage)

            capturedImage = image
            self.storedImage = storedImage
            fieldObservation = observation
            phase = .reviewing
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    func updateHumanNotes(_ notes: String) {
        guard let fieldObservation,
              let fieldObservationStore else {
            return
        }

        do {
            self.fieldObservation = try fieldObservationStore.updateHumanNotes(
                observationID: fieldObservation.observationID,
                notes: notes
            )
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    func retake() async {
        capturedImage = nil
        storedImage = nil
        fieldObservation = nil
        await startPreview()
    }

    func stopPreview() {
        provider?.stop()
    }

    private static func prepareImportedImage(from data: Data) throws -> (data: Data, pixelWidth: Int?, pixelHeight: Int?) {
        guard let image = UIImage(data: data) else {
            throw PhotoLibraryImportError.invalidImageData
        }

        guard let jpegData = image.jpegData(compressionQuality: 0.92) else {
            throw PhotoLibraryImportError.imageEncodingFailed
        }

        return (
            data: jpegData,
            pixelWidth: Int(image.size.width * image.scale),
            pixelHeight: Int(image.size.height * image.scale)
        )
    }
}

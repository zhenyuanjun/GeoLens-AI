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
    case failed(AppFailure)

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
            phase = .failed(
                AppFailure(kind: .captureFailed, context: .capture)
            )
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
            try await withTimeout(seconds: 15) {
                try await provider.start()
            }
            previewSession = provider.previewSession
            phase = .previewing
        } catch is CancellationError {
            phase = capturedImage == nil ? .idle : .reviewing
        } catch {
            previewSession = provider.previewSession
            phase = .failed(failure(for: error, context: .capture))
        }
    }

    func importPhoto(imageData: Data, captureMode: CaptureMode) async {
        guard let imageStorageService else {
            phase = .failed(
                AppFailure(kind: .localStorageFailed, context: .localStorage)
            )
            return
        }

        guard let fieldObservationStore else {
            phase = .failed(
                AppFailure(kind: .localStorageFailed, context: .localStorage)
            )
            return
        }

        phase = .importing

        do {
            guard imageData.count <= ImageStorageService.maximumImageByteCount else {
                throw ImageStorageError.imageTooLarge(byteCount: imageData.count)
            }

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
            capturedImage = image
            let storedImage = try imageStorageService.save(image, metadata: metadata)
            self.storedImage = storedImage
            let observation = try fieldObservationStore.createObservation(for: storedImage)

            provider?.stop()
            previewSession = nil
            fieldObservation = observation
            phase = .reviewing
        } catch {
            phase = .failed(failure(for: error, context: .photoImport))
        }
    }

    func markImportFailed(_ error: Error) {
        phase = .failed(failure(for: error, context: .photoImport))
    }

    func capturePhoto(captureMode: CaptureMode) async {
        guard let provider else {
            phase = .failed(
                AppFailure(kind: .captureFailed, context: .capture)
            )
            return
        }

        guard let imageStorageService else {
            phase = .failed(
                AppFailure(kind: .localStorageFailed, context: .localStorage)
            )
            return
        }

        guard let fieldObservationStore else {
            phase = .failed(
                AppFailure(kind: .localStorageFailed, context: .localStorage)
            )
            return
        }

        phase = .capturing

        do {
            let image = try await withTimeout(seconds: 15) {
                try await provider.capturePhoto()
            }
            defer {
                provider.stop()
            }

            let metadata = CaptureMetadata.current(
                captureMode: captureMode,
                timestamp: image.capturedAt
            )
            capturedImage = image
            let storedImage = try imageStorageService.save(image, metadata: metadata)
            self.storedImage = storedImage
            let observation = try fieldObservationStore.createObservation(for: storedImage)

            fieldObservation = observation
            phase = .reviewing
        } catch {
            phase = .failed(failure(for: error, context: .capture))
        }
    }

    func updateHumanNotes(_ notes: String) {
        guard let fieldObservation,
              let fieldObservationStore else {
            return
        }

        let updatedObservation = fieldObservation.updatingHumanNotes(notes)
        self.fieldObservation = updatedObservation

        do {
            try fieldObservationStore.update(updatedObservation)
        } catch {
            phase = .failed(failure(for: error, context: .localStorage))
        }
    }

    func retryLocalPreparation() {
        guard let storedImage,
              let fieldObservationStore else {
            phase = .failed(
                AppFailure(kind: .localStorageFailed, context: .localStorage)
            )
            return
        }

        do {
            if let fieldObservation {
                try fieldObservationStore.update(fieldObservation)
            } else {
                fieldObservation = try fieldObservationStore.createObservation(for: storedImage)
            }
            phase = .reviewing
        } catch {
            phase = .failed(failure(for: error, context: .localStorage))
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

    private func failure(
        for error: Error,
        context: AppFailureContext
    ) -> AppFailure {
        if let providerError = error as? CaptureProviderError {
            switch providerError {
            case .permissionDenied, .permissionRestricted:
                return AppFailure(kind: .cameraPermissionDenied, context: .capture)
            case .cameraUnavailable, .configurationFailed, .captureAlreadyInProgress, .captureFailed:
                return AppFailure(kind: .captureFailed, context: .capture)
            }
        }

        if let storageError = error as? ImageStorageError {
            switch storageError {
            case .imageTooLarge:
                return AppFailure(kind: .imageTooLarge, context: context)
            case .unsupportedImageType:
                return AppFailure(kind: .unsupportedImage, context: context)
            case .applicationSupportUnavailable, .missingImageFile:
                return AppFailure(kind: .localStorageFailed, context: .localStorage)
            }
        }

        if error is PhotoLibraryImportError {
            return AppFailure(kind: .unsupportedImage, context: .photoImport)
        }

        if error is FieldObservationStoreError {
            return AppFailure(kind: .localStorageFailed, context: .localStorage)
        }

        return AppFailure.presenting(error, context: context)
    }
}

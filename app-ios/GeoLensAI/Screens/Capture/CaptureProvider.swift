@preconcurrency import AVFoundation
import UIKit

enum CaptureAuthorizationState: Equatable {
    case notDetermined
    case authorized
    case denied
    case restricted
    case unknown
}

enum CaptureProviderError: LocalizedError {
    case cameraUnavailable
    case permissionDenied
    case permissionRestricted
    case configurationFailed(String)
    case captureAlreadyInProgress
    case captureFailed(String)

    var errorDescription: String? {
        switch self {
        case .cameraUnavailable:
            return "No camera is available on this device."
        case .permissionDenied:
            return "Camera access is denied. Enable camera permission in Settings to capture a scan."
        case .permissionRestricted:
            return "Camera access is restricted on this device."
        case .configurationFailed(let message):
            return "Camera could not be configured: \(message)"
        case .captureAlreadyInProgress:
            return "A photo capture is already in progress."
        case .captureFailed(let message):
            return "Photo capture failed: \(message)"
        }
    }
}

protocol CaptureProvider: AnyObject {
    var previewSession: AVCaptureSession? { get }
    var authorizationState: CaptureAuthorizationState { get }

    func start() async throws
    func stop()
    func capturePhoto() async throws -> CapturedImage
}

final class MockCaptureProvider: CaptureProvider {
    var previewSession: AVCaptureSession? { nil }

    var authorizationState: CaptureAuthorizationState {
        .authorized
    }

    func start() async throws {}

    func stop() {}

    func capturePhoto() async throws -> CapturedImage {
        let size = CGSize(width: 1200, height: 1600)
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { context in
            UIColor(red: 0.06, green: 0.08, blue: 0.08, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))

            UIColor(red: 0.18, green: 0.56, blue: 0.51, alpha: 1).setStroke()
            let gridPath = UIBezierPath()
            stride(from: 120, through: 1080, by: 160).forEach { x in
                gridPath.move(to: CGPoint(x: x, y: 120))
                gridPath.addLine(to: CGPoint(x: x, y: 1480))
            }
            stride(from: 160, through: 1440, by: 160).forEach { y in
                gridPath.move(to: CGPoint(x: 80, y: y))
                gridPath.addLine(to: CGPoint(x: 1120, y: y))
            }
            gridPath.lineWidth = 2
            gridPath.stroke(with: .normal, alpha: 0.35)

            UIColor(red: 0.68, green: 0.72, blue: 0.66, alpha: 1).setFill()
            let rockPath = UIBezierPath()
            rockPath.move(to: CGPoint(x: 270, y: 870))
            rockPath.addCurve(to: CGPoint(x: 390, y: 520), controlPoint1: CGPoint(x: 210, y: 720), controlPoint2: CGPoint(x: 260, y: 560))
            rockPath.addCurve(to: CGPoint(x: 770, y: 440), controlPoint1: CGPoint(x: 520, y: 430), controlPoint2: CGPoint(x: 650, y: 380))
            rockPath.addCurve(to: CGPoint(x: 960, y: 730), controlPoint1: CGPoint(x: 920, y: 520), controlPoint2: CGPoint(x: 1030, y: 610))
            rockPath.addCurve(to: CGPoint(x: 820, y: 1110), controlPoint1: CGPoint(x: 1020, y: 900), controlPoint2: CGPoint(x: 940, y: 1050))
            rockPath.addCurve(to: CGPoint(x: 420, y: 1140), controlPoint1: CGPoint(x: 680, y: 1190), controlPoint2: CGPoint(x: 520, y: 1210))
            rockPath.addCurve(to: CGPoint(x: 270, y: 870), controlPoint1: CGPoint(x: 320, y: 1070), controlPoint2: CGPoint(x: 250, y: 990))
            rockPath.close()
            rockPath.fill()

            UIColor(red: 0.90, green: 0.84, blue: 0.62, alpha: 1).setStroke()
            let veinPath = UIBezierPath()
            veinPath.move(to: CGPoint(x: 360, y: 900))
            veinPath.addCurve(to: CGPoint(x: 780, y: 590), controlPoint1: CGPoint(x: 510, y: 820), controlPoint2: CGPoint(x: 640, y: 670))
            veinPath.addCurve(to: CGPoint(x: 880, y: 520), controlPoint1: CGPoint(x: 830, y: 560), controlPoint2: CGPoint(x: 850, y: 540))
            veinPath.lineWidth = 18
            veinPath.lineCapStyle = .round
            veinPath.stroke()

            let label = "Sample Photo"
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 54, weight: .semibold),
                .foregroundColor: UIColor.white.withAlphaComponent(0.88)
            ]
            label.draw(at: CGPoint(x: 88, y: 1360), withAttributes: attributes)
        }

        guard let data = image.jpegData(compressionQuality: 0.9) else {
            throw CaptureProviderError.captureFailed("Simulator image data could not be encoded.")
        }

        return CapturedImage(
            imageData: data,
            imageUTType: "public.jpeg",
            source: "Sample photo",
            pixelWidth: Int(size.width),
            pixelHeight: Int(size.height)
        )
    }
}

final class AVCaptureProvider: NSObject, CaptureProvider, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    private let captureSession = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private let sessionQueue = DispatchQueue(label: "com.geolens.ai.capture.session")

    private var isConfigured = false
    private var captureContinuation: CheckedContinuation<CapturedImage, Error>?

    var previewSession: AVCaptureSession? {
        captureSession
    }

    var authorizationState: CaptureAuthorizationState {
        Self.authorizationState(for: AVCaptureDevice.authorizationStatus(for: .video))
    }

    func start() async throws {
        try await ensureCameraAccess()
        try await configureSessionIfNeeded()

        await withCheckedContinuation { continuation in
            sessionQueue.async { [captureSession] in
                if !captureSession.isRunning {
                    captureSession.startRunning()
                }
                continuation.resume()
            }
        }
    }

    func stop() {
        sessionQueue.async { [captureSession] in
            if captureSession.isRunning {
                captureSession.stopRunning()
            }
        }
    }

    func capturePhoto() async throws -> CapturedImage {
        guard captureContinuation == nil else {
            throw CaptureProviderError.captureAlreadyInProgress
        }

        return try await withCheckedThrowingContinuation { continuation in
            captureContinuation = continuation

            let settings = AVCapturePhotoSettings()
            settings.flashMode = .off
            if photoOutput.maxPhotoQualityPrioritization.rawValue >= AVCapturePhotoOutput.QualityPrioritization.balanced.rawValue {
                settings.photoQualityPrioritization = .balanced
            }

            photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let error {
            resumeCapture(throwing: CaptureProviderError.captureFailed(error.localizedDescription))
            return
        }

        guard let data = photo.fileDataRepresentation() else {
            resumeCapture(throwing: CaptureProviderError.captureFailed("Camera returned no image data."))
            return
        }

        let dimensions = photo.resolvedSettings.photoDimensions
        let capturedImage = CapturedImage(
            imageData: data,
            imageUTType: "public.jpeg",
            source: "iPhone camera",
            pixelWidth: Int(dimensions.width),
            pixelHeight: Int(dimensions.height)
        )

        resumeCapture(returning: capturedImage)
    }

    private func ensureCameraAccess() async throws {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return
        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            if granted {
                return
            }
            throw CaptureProviderError.permissionDenied
        case .denied:
            throw CaptureProviderError.permissionDenied
        case .restricted:
            throw CaptureProviderError.permissionRestricted
        @unknown default:
            throw CaptureProviderError.permissionDenied
        }
    }

    private func configureSessionIfNeeded() async throws {
        try await withCheckedThrowingContinuation { continuation in
            sessionQueue.async {
                do {
                    try self.configureSession()
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func configureSession() throws {
        guard !isConfigured else {
            return
        }

        captureSession.beginConfiguration()
        defer {
            captureSession.commitConfiguration()
        }

        captureSession.sessionPreset = .photo

        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
            ?? AVCaptureDevice.default(for: .video) else {
            throw CaptureProviderError.cameraUnavailable
        }

        let input = try AVCaptureDeviceInput(device: camera)
        guard captureSession.canAddInput(input) else {
            throw CaptureProviderError.configurationFailed("Camera input is not supported.")
        }
        captureSession.addInput(input)

        guard captureSession.canAddOutput(photoOutput) else {
            throw CaptureProviderError.configurationFailed("Photo output is not supported.")
        }
        captureSession.addOutput(photoOutput)

        if photoOutput.maxPhotoQualityPrioritization.rawValue >= AVCapturePhotoOutput.QualityPrioritization.balanced.rawValue {
            photoOutput.maxPhotoQualityPrioritization = .balanced
        }

        isConfigured = true
    }

    private func resumeCapture(returning image: CapturedImage) {
        let continuation = captureContinuation
        captureContinuation = nil
        continuation?.resume(returning: image)
    }

    private func resumeCapture(throwing error: Error) {
        let continuation = captureContinuation
        captureContinuation = nil
        continuation?.resume(throwing: error)
    }

    private static func authorizationState(for status: AVAuthorizationStatus) -> CaptureAuthorizationState {
        switch status {
        case .notDetermined:
            return .notDetermined
        case .authorized:
            return .authorized
        case .denied:
            return .denied
        case .restricted:
            return .restricted
        @unknown default:
            return .unknown
        }
    }
}

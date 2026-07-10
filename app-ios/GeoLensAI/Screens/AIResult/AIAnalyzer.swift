import Foundation

struct AIAnalysisContext: Equatable {
    let scanID: UUID
    let capturedAt: Date
    let source: String
}

protocol AIAnalyzer {
    func analyze(
        image: StoredCapturedImage,
        metadata: CaptureMetadata,
        session: ScanSession,
        context: AIAnalysisContext
    ) async throws -> AIAnalysisResult
}

struct MockAIAnalyzer: AIAnalyzer {
    func analyze(
        image: StoredCapturedImage,
        metadata: CaptureMetadata,
        session: ScanSession,
        context: AIAnalysisContext
    ) async throws -> AIAnalysisResult {
        guard FileManager.default.fileExists(atPath: image.localURL.path) else {
            throw ImageStorageError.missingImageFile(image.localURL)
        }

        try await Task.sleep(nanoseconds: 450_000_000)

        let shouldSave = metadata.captureMode != .macro
        let confidence = shouldSave ? deterministicConfidence(for: image, base: baseConfidence(for: metadata)) : deterministicConfidence(for: image, base: 0.42)

        if shouldSave {
            return AIAnalysisResult(
                summary: observation(for: metadata),
                confidence: confidence,
                recommendation: recommendedAction(for: metadata),
                shouldSave: true,
                reason: reasoning(for: metadata, session: session)
            )
        }

        return AIAnalysisResult(
            summary: "The frame is narrow for a durable field record.",
            confidence: confidence,
            recommendation: "Retake the photo with clearer framing before creating a sample draft.",
            shouldSave: false,
            reason: "Macro frames can miss surrounding context. A wider rock or microscope capture will be easier to compare later."
        )
    }

    private func baseConfidence(for metadata: CaptureMetadata) -> Double {
        switch metadata.captureMode {
        case .rock:
            return 0.76
        case .microscope:
            return 0.82
        case .macro:
            return 0.42
        }
    }

    private func observation(for metadata: CaptureMetadata) -> String {
        switch metadata.captureMode {
        case .rock:
            return "The field photo has enough surface context for a sample decision."
        case .microscope:
            return "The microscope frame is ready for a 200x field read and worth keeping with the sample notes."
        case .macro:
            return "The close-up frame needs more surrounding context."
        }
    }

    private func recommendedAction(for metadata: CaptureMetadata) -> String {
        switch metadata.captureMode {
        case .rock:
            return "Save this as a sample if the site context matters."
        case .microscope:
            return "Save this microscope read with the sample draft."
        case .macro:
            return "Retake with more context before saving."
        }
    }

    private func reasoning(for metadata: CaptureMetadata, session: ScanSession) -> String {
        if metadata.captureMode == .microscope {
            return "Mode is Microscope with \(metadata.magnification ?? "field") magnification, so preserving this frame helps compare texture and grains later."
        }

        return "The frame has enough context for field triage and can be linked to sample \(session.linkedSampleDraft.sampleNumber)."
    }

    private func deterministicConfidence(for image: StoredCapturedImage, base: Double) -> Double {
        let adjustment = Double(image.byteCount % 9) / 100
        return min(base + adjustment, 0.92)
    }
}

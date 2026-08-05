import Foundation

struct RemoteAIAnalyzer: AIAnalyzer {
    private let apiClient: APIClient
    private let accountService: AccountService
    private let fileManager: FileManager
    private let encoder: JSONEncoder

    init(
        apiClient: APIClient,
        accountService: AccountService,
        fileManager: FileManager = .default,
        encoder: JSONEncoder = JSONCoding.encoder
    ) {
        self.apiClient = apiClient
        self.accountService = accountService
        self.fileManager = fileManager
        self.encoder = encoder
    }

    func analyze(
        image: StoredCapturedImage,
        metadata: CaptureMetadata,
        session: ScanSession,
        context: AIAnalysisContext
    ) async throws -> AIAnalysisResult {
        print("[GeoLensAI][Analysis] started scan=\(session.scanID.uuidString)")
        guard fileManager.fileExists(atPath: image.localURL.path) else {
            print("[GeoLensAI][Analysis] stopped: image file missing")
            throw ImageStorageError.missingImageFile(image.localURL)
        }

        print("[GeoLensAI][Analysis] loading usage before analysis request")
        let usage = try await accountService.loadUsage()
        if usage.isQuotaExhausted {
            print("[GeoLensAI][Analysis] stopped: quota exhausted")
            throw AccountError.quotaExceeded(usage)
        }

        let imageData = try Data(contentsOf: image.localURL)
        let observation = session.fieldObservation ?? FieldObservation.initial(for: image)
        let response = try await apiClient.sendMultipart(
            .analyzeFieldObservation,
            parts: [
                .file(
                    name: "image",
                    filename: image.filename,
                    contentType: mimeType(for: image.imageUTType),
                    data: imageData
                ),
                .field(name: "field_observation", value: try formJSONString(from: observation)),
                .field(name: "capture_metadata", value: try formJSONString(from: metadata))
            ],
            responseType: FieldObservation.self
        )

        print("[GeoLensAI][Analysis] analysis response decoded")

        return AIAnalysisResult(
            analyzedAt: response.updatedAt,
            summary: response.aiSummary ?? fallbackSummary(for: response),
            confidence: response.confidence ?? 0,
            recommendation: response.recommendedAction
                ?? response.recommendedNextSteps?.first
                ?? fallbackRecommendation(for: response),
            shouldSave: response.shouldKeepSample ?? shouldKeep(response),
            reason: reasoning(for: response, context: context),
            fieldObservation: response
        )
    }

    private func formJSONString<T: Encodable>(from value: T) throws -> String {
        let data = try encoder.encode(value)
        guard let string = String(data: data, encoding: .utf8) else {
            throw APIError.encodingFailed
        }
        return string
    }

    private func mimeType(for imageUTType: String) -> String {
        let normalizedType = imageUTType.lowercased()

        if normalizedType.contains("png") {
            return "image/png"
        }

        if normalizedType.contains("heic") || normalizedType.contains("heif") {
            return "image/heic"
        }

        return "image/jpeg"
    }

    private func fallbackSummary(for observation: FieldObservation) -> String {
        if let texture = observation.texture, !texture.isEmpty {
            return "Observed \(texture.lowercased()) texture in the captured field image."
        }

        return "Backend analysis returned a structured field observation."
    }

    private func fallbackRecommendation(for observation: FieldObservation) -> String {
        if observation.shouldKeepSample == false {
            return "Retake the photo before saving this sample."
        }

        return "Review the observation and save if it supports the field record."
    }

    private func shouldKeep(_ observation: FieldObservation) -> Bool {
        if let confidence = observation.confidence {
            return confidence >= 0.5
        }

        return true
    }

    private func reasoning(for observation: FieldObservation, context: AIAnalysisContext) -> String {
        if let supportingEvidence = observation.supportingEvidence, !supportingEvidence.isEmpty {
            return supportingEvidence.joined(separator: " ")
        }

        if let geologicalReasoning = observation.geologicalReasoning, !geologicalReasoning.isEmpty {
            return geologicalReasoning.joined(separator: " ")
        }

        var evidence: [String] = []

        if let texture = observation.texture, !texture.isEmpty {
            evidence.append("texture: \(texture)")
        }

        if let grainSize = observation.grainSize, !grainSize.isEmpty {
            evidence.append("grain size: \(grainSize)")
        }

        if let grainVisibility = observation.grainVisibility, !grainVisibility.isEmpty {
            evidence.append("grain visibility: \(grainVisibility)")
        }

        if !observation.dominantColors.isEmpty {
            evidence.append("colors: \(observation.dominantColors.joined(separator: ", "))")
        }

        if let reflectiveParticles = observation.reflectiveParticles {
            evidence.append(reflectiveParticles ? "reflective particles visible" : "reflective particles not visible")
        }

        if let fracturesVisible = observation.fracturesVisible, fracturesVisible {
            evidence.append("fractures visible")
        }

        if let crystalBoundariesVisible = observation.crystalBoundariesVisible, crystalBoundariesVisible {
            evidence.append("crystal boundaries visible")
        }

        if observation.veinsVisible == true {
            evidence.append("veins visible")
        }

        if evidence.isEmpty {
            return "Remote field observation completed for \(context.source)."
        }

        return "Remote field observation used \(evidence.joined(separator: "; "))."
    }
}

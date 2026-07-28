import Foundation

final class RemoteRepository: GeoLensRepository {
    private let apiClient: APIClient
    private let fileManager: FileManager

    init(apiClient: APIClient, fileManager: FileManager = .default) {
        self.apiClient = apiClient
        self.fileManager = fileManager
    }

    func listProjects() async throws -> [ProjectDTO] {
        try await apiClient.send(.listProjects, responseType: [ProjectDTO].self)
    }

    func listSamples(projectID: UUID?) async throws -> [SampleDTO] {
        try await apiClient.send(.listSamples(projectID: projectID), responseType: [SampleDTO].self)
    }

    func createSample(_ request: SampleCreateRequestDTO) async throws -> SampleDTO {
        try await apiClient.send(.createSample, body: request, responseType: SampleDTO.self)
    }

    func saveSample(_ request: SamplePersistenceRequest) async throws -> SamplePersistenceResult {
        if let storedImage = request.storedImage {
            try validatePersistedImage(storedImage)
        }

        debugSubmission("Sending POST /samples for \(request.sample.sampleNumber)")
        let sample = try await createSample(request.sample)
        debugSubmission("POST /samples created \(sample.id.uuidString)")

        do {
            let photo: SamplePhotoDTO?
            if let storedImage = request.storedImage {
                debugSubmission("Uploading linked image for sample \(sample.id.uuidString)")
                do {
                    photo = try await uploadPersistedImage(
                        storedImage,
                        observation: request.fieldObservation,
                        sampleID: sample.id
                    )
                } catch {
                    throw ContextualFailure(
                        underlyingFailure: error,
                        failureContext: .upload
                    )
                }
                debugSubmission("Linked image upload succeeded for sample \(sample.id.uuidString)")
            } else {
                photo = nil
                debugSubmission("No linked image was available for sample \(sample.id.uuidString)")
            }

            let aiResult: AIResultDTO?
            if let analysis = request.analysis {
                debugSubmission("Persisting the existing AI result for sample \(sample.id.uuidString)")
                var observation = analysis.fieldObservation ?? request.fieldObservation
                observation?.sampleID = sample.id
                let aiRequest = AIResultCreateRequestDTO(
                    analysis: analysis,
                    fieldObservation: observation
                )
                aiResult = try await apiClient.send(
                    .createAIResult(sampleID: sample.id),
                    body: aiRequest,
                    responseType: AIResultDTO.self
                )
                debugSubmission("AI result persistence succeeded for sample \(sample.id.uuidString)")
            } else {
                aiResult = nil
                debugSubmission("No existing AI result was available for sample \(sample.id.uuidString)")
            }

            return SamplePersistenceResult(sample: sample, photo: photo, aiResult: aiResult)
        } catch {
            debugSubmission("Linked persistence failed for sample \(sample.id.uuidString): \(error.localizedDescription); deleting partial sample")
            try? await deleteSample(id: sample.id)
            throw error
        }
    }

    func getSample(sampleID: UUID) async throws -> SampleDTO {
        try await apiClient.send(.getSample(sampleID), responseType: SampleDTO.self)
    }

    func deleteSample(id: UUID) async throws {
        _ = try await apiClient.send(.deleteSample(id), responseType: EmptyResponse.self)
    }

    func samplePhotos(sampleID: UUID) async throws -> [SamplePhotoDTO] {
        try await apiClient.send(.listSamplePhotos(sampleID: sampleID), responseType: [SamplePhotoDTO].self)
    }

    func listAIResults(sampleID: UUID) async throws -> [AIResultDTO] {
        try await apiClient.send(.listAIResults(sampleID: sampleID), responseType: [AIResultDTO].self)
    }

    func listReports(sampleID: UUID) async throws -> [ReportDTO] {
        try await apiClient.send(.listReports(sampleID: sampleID), responseType: [ReportDTO].self)
    }

    func labResults(sampleID: UUID) async throws -> [LabResultDTO] {
        try await apiClient.send(.listLabResults(sampleID: sampleID), responseType: [LabResultDTO].self)
    }

    func feedback(sampleID: UUID) async throws -> [FeedbackDTO] {
        try await apiClient.send(.listFeedback(sampleID: sampleID), responseType: [FeedbackDTO].self)
    }

    func analyzeSample(sampleID: UUID) async throws -> AIResultDTO {
        try await apiClient.send(.analyzeSample(sampleID: sampleID), responseType: AIResultDTO.self)
    }

    private func uploadPersistedImage(
        _ image: StoredCapturedImage,
        observation: FieldObservation?,
        sampleID: UUID
    ) async throws -> SamplePhotoDTO {
        let imageData = try Data(contentsOf: image.localURL)
        var parts: [MultipartFormPart] = [
            .file(
                name: "image",
                filename: image.filename,
                contentType: mimeType(for: image.imageUTType),
                data: imageData
            ),
            .field(name: "photo_type", value: image.captureMetadata.captureMode.samplePhotoType),
            .field(name: "captured_at", value: iso8601String(from: image.captureMetadata.timestamp)),
            .field(name: "capture_device", value: image.captureMetadata.deviceModel)
        ]

        if let magnification = image.captureMetadata.magnification {
            parts.append(.field(name: "magnification", value: magnification))
        }

        if let notes = observation?.humanNotes.trimmingCharacters(in: .whitespacesAndNewlines),
           !notes.isEmpty {
            parts.append(.field(name: "notes", value: notes))
        }

        return try await apiClient.sendMultipart(
            .uploadSamplePhoto(sampleID: sampleID),
            parts: parts,
            responseType: SamplePhotoDTO.self
        )
    }

    private func validatePersistedImage(_ image: StoredCapturedImage) throws {
        guard fileManager.fileExists(atPath: image.localURL.path),
              (try image.localURL.resourceValues(forKeys: [.isRegularFileKey])).isRegularFile == true else {
            throw ImageStorageError.missingImageFile(image.localURL)
        }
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

    private func iso8601String(from date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }

    private func debugSubmission(_ message: String) {
        #if DEBUG
        print("[GeoLensAI][RemoteSamplePersistence] \(message)")
        #endif
    }
}

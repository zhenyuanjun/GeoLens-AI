import Foundation

final class MockRepository: GeoLensRepository {
    private let userID = UUID(uuidString: "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa")!
    private let projectID = UUID(uuidString: "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb")!
    private let sampleIDs = [
        UUID(uuidString: "cccccccc-cccc-cccc-cccc-cccccccccc01")!,
        UUID(uuidString: "cccccccc-cccc-cccc-cccc-cccccccccc02")!,
        UUID(uuidString: "cccccccc-cccc-cccc-cccc-cccccccccc03")!
    ]
    private let timestamp = Date(timeIntervalSince1970: 1_783_000_000)
    private var createdSamples: [SampleDTO] = []
    private var createdPhotos: [UUID: [SamplePhotoDTO]] = [:]
    private var createdAIResults: [UUID: [AIResultDTO]] = [:]
    private var deletedSampleIDs: Set<UUID> = []

    func listProjects() async throws -> [ProjectDTO] {
        [
            ProjectDTO(
                id: projectID,
                userID: userID,
                name: "El Capitan",
                description: "MVP field screening project",
                locationText: "Arizona",
                createdAt: timestamp,
                updatedAt: timestamp
            )
        ]
    }

    func createProject(_ request: ProjectCreateRequestDTO) async throws -> ProjectDTO {
        ProjectDTO(
            id: UUID(),
            userID: request.userID,
            name: request.name,
            description: request.description,
            locationText: request.locationText,
            createdAt: Date(),
            updatedAt: Date()
        )
    }

    func listSamples(projectID: UUID?) async throws -> [SampleDTO] {
        let samples = (createdSamples + sampleDTOs())
            .filter { !deletedSampleIDs.contains($0.id) }
        guard let projectID else {
            return samples
        }

        return samples.filter { $0.projectID == projectID }
    }

    func createSample(_ request: SampleCreateRequestDTO) async throws -> SampleDTO {
        let sample = SampleDTO(
            id: UUID(),
            projectID: request.projectID,
            sampleNumber: request.sampleNumber,
            sampleType: request.sampleType,
            mineName: request.mineName,
            collectorName: request.collectorName,
            latitude: request.latitude,
            longitude: request.longitude,
            gpsAccuracyM: request.gpsAccuracyM,
            depthFrom: request.depthFrom,
            depthTo: request.depthTo,
            notes: request.notes,
            status: request.status,
            createdAt: timestamp,
            updatedAt: timestamp
        )

        createdSamples.removeAll { $0.id == sample.id }
        createdSamples.insert(sample, at: 0)
        return sample
    }

    func saveSample(_ request: SamplePersistenceRequest) async throws -> SamplePersistenceResult {
        if let image = request.storedImage,
           !FileManager.default.fileExists(atPath: image.localURL.path) {
            throw ImageStorageError.missingImageFile(image.localURL)
        }

        let sample = try await createSample(request.sample)
        let photo = request.storedImage.map { image in
            SamplePhotoDTO(
                id: UUID(),
                sampleID: sample.id,
                imageURL: image.localURL.absoluteString,
                thumbnailURL: nil,
                photoType: image.captureMetadata.captureMode.samplePhotoType,
                magnification: image.captureMetadata.magnification,
                lightingType: nil,
                captureDevice: image.captureMetadata.deviceModel,
                notes: request.fieldObservation?.humanNotes,
                capturedAt: image.captureMetadata.timestamp,
                createdAt: Date()
            )
        }

        let aiResult = request.analysis.map { analysis in
            var observation = analysis.fieldObservation ?? request.fieldObservation
            observation?.sampleID = sample.id
            return persistedAIResult(
                analysis: analysis,
                observation: observation,
                sampleID: sample.id
            )
        }

        createdPhotos[sample.id] = photo.map { [$0] } ?? []
        createdAIResults[sample.id] = aiResult.map { [$0] } ?? []
        return SamplePersistenceResult(sample: sample, photo: photo, aiResult: aiResult)
    }

    func getSample(sampleID: UUID) async throws -> SampleDTO {
        try ensureSampleWasNotDeleted(sampleID)

        if let sample = createdSamples.first(where: { $0.id == sampleID }) {
            return sample
        }

        if let sample = sampleDTOs().first(where: { $0.id == sampleID }) {
            return sample
        }

        return sampleDTOs()[0]
    }

    func deleteSample(id: UUID) async throws {
        let exists = createdSamples.contains { $0.id == id }
            || sampleIDs.contains(id)

        guard exists, !deletedSampleIDs.contains(id) else {
            throw APIError.requestFailed(statusCode: 404, message: "Sample not found")
        }

        createdSamples.removeAll { $0.id == id }
        createdPhotos.removeValue(forKey: id)
        createdAIResults.removeValue(forKey: id)
        deletedSampleIDs.insert(id)
    }

    func samplePhotos(sampleID: UUID) async throws -> [SamplePhotoDTO] {
        try ensureSampleWasNotDeleted(sampleID)

        if let photos = createdPhotos[sampleID] {
            return photos
        }

        return [
            SamplePhotoDTO(
                id: UUID(uuidString: "dddddddd-dddd-dddd-dddd-dddddddddd01")!,
                sampleID: sampleID,
                imageURL: "mock://sample-photo-overview",
                thumbnailURL: nil,
                photoType: "overview",
                magnification: nil,
                lightingType: "ambient",
                captureDevice: "iPhone",
                notes: "Mock overview image placeholder",
                capturedAt: timestamp,
                createdAt: timestamp
            )
        ]
    }

    func listAIResults(sampleID: UUID) async throws -> [AIResultDTO] {
        try ensureSampleWasNotDeleted(sampleID)

        if let results = createdAIResults[sampleID] {
            return results
        }

        return [try await analyzeSample(sampleID: sampleID)]
    }

    func listReports(sampleID: UUID) async throws -> [ReportDTO] {
        try ensureSampleWasNotDeleted(sampleID)

        return [
            ReportDTO(
                id: UUID(uuidString: "eeeeeeee-eeee-eeee-eeee-eeeeeeeeee01")!,
                sampleID: sampleID,
                reportType: "PDF",
                reportURL: "mock://sample-report.pdf",
                generatedBy: userID,
                createdAt: timestamp
            )
        ]
    }

    func labResults(sampleID: UUID) async throws -> [LabResultDTO] {
        try ensureSampleWasNotDeleted(sampleID)

        return [
            LabResultDTO(
                id: UUID(uuidString: "ffffffff-ffff-ffff-ffff-ffffffffff01")!,
                sampleID: sampleID,
                testType: "XRF",
                labName: "Pilot Lab",
                resultJSON: [
                    "elements": .array([
                        .object(["symbol": .string("Fe"), "value": .number(12.4), "unit": .string("%")])
                    ])
                ],
                reportURL: nil,
                qaStatus: "pending",
                reportedAt: nil,
                createdAt: timestamp
            )
        ]
    }

    func feedback(sampleID: UUID) async throws -> [FeedbackDTO] {
        try ensureSampleWasNotDeleted(sampleID)

        return [
            FeedbackDTO(
                id: UUID(uuidString: "99999999-9999-9999-9999-999999999901")!,
                sampleID: sampleID,
                aiResultID: nil,
                feedbackType: "note",
                correctedMineralsJSON: nil,
                comment: "Mock field review note.",
                createdBy: userID,
                createdAt: timestamp
            )
        ]
    }

    func analyzeSample(sampleID: UUID) async throws -> AIResultDTO {
        try ensureSampleWasNotDeleted(sampleID)

        let sample = samplePreview(for: sampleID)
        return AIResultDTO(
            id: UUID(uuidString: "88888888-8888-8888-8888-888888888801")!,
            sampleID: sampleID,
            modelName: "geolens-mock-vision",
            modelVersion: "mock-v0.1",
            mineralsJSON: [
                "predictions": .array(
                    sample.minerals.map { mineral in
                        .object([
                            "name": .string(mineral.name),
                            "confidence": .number(mineral.confidence)
                        ])
                    }
                )
            ],
            textureDescription: sample.texture,
            grainSizeBand: sample.grainSize,
            evidenceNotes: "Mock visible-feature notes for scaffold mode.",
            recommendation: sample.recommendation,
            economicPotential: sample.economicPotential.lowercased(),
            confidenceScore: Decimal(sample.confidence),
            summary: sample.texture,
            shouldSave: true,
            reason: "Mock visible-feature notes for scaffold mode.",
            analyzedAt: timestamp,
            fieldObservation: nil,
            createdAt: timestamp
        )
    }

    private func ensureSampleWasNotDeleted(_ sampleID: UUID) throws {
        guard !deletedSampleIDs.contains(sampleID) else {
            throw APIError.requestFailed(statusCode: 404, message: "Sample not found")
        }
    }

    private func persistedAIResult(
        analysis: AIAnalysisResult,
        observation: FieldObservation?,
        sampleID: UUID
    ) -> AIResultDTO {
        AIResultDTO(
            id: UUID(),
            sampleID: sampleID,
            modelName: "geolens-mock-vision",
            modelVersion: "mock-v0.1",
            mineralsJSON: ["predictions": .array([])],
            textureDescription: observation?.texture,
            grainSizeBand: observation?.grainSize,
            evidenceNotes: analysis.reason,
            recommendation: analysis.recommendation,
            economicPotential: nil,
            confidenceScore: Decimal(string: String(analysis.confidence)),
            summary: analysis.summary,
            shouldSave: analysis.shouldSave,
            reason: analysis.reason,
            analyzedAt: analysis.analyzedAt,
            fieldObservation: observation,
            createdAt: Date()
        )
    }

    private func samplePreview(for sampleID: UUID) -> SamplePreview {
        guard let index = sampleIDs.firstIndex(of: sampleID),
              MockData.samples.indices.contains(index) else {
            return MockData.samples[0]
        }

        return MockData.samples[index]
    }

    private func sampleDTOs() -> [SampleDTO] {
        MockData.samples.enumerated().map { index, sample in
            SampleDTO(
                id: sampleIDs[index],
                projectID: self.projectID,
                sampleNumber: sample.sampleNumber,
                sampleType: sample.sampleType,
                mineName: sample.mineName,
                collectorName: sample.collector,
                latitude: nil,
                longitude: nil,
                gpsAccuracyM: nil,
                depthFrom: nil,
                depthTo: nil,
                notes: sample.notes,
                status: sample.status.lowercased(),
                createdAt: timestamp,
                updatedAt: timestamp
            )
        }
    }
}

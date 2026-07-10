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

    func listSamples(projectID: UUID?) async throws -> [SampleDTO] {
        let samples = createdSamples + sampleDTOs()
        guard let projectID else {
            return samples
        }

        return samples.filter { $0.projectID == projectID }
    }

    func createSample(_ request: SampleCreateRequestDTO) async throws -> SampleDTO {
        let sample = SampleDTO(
            id: UUID(uuidString: "cccccccc-cccc-cccc-cccc-cccccccccc99")!,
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

    func getSample(sampleID: UUID) async throws -> SampleDTO {
        if let sample = createdSamples.first(where: { $0.id == sampleID }) {
            return sample
        }

        if let sample = sampleDTOs().first(where: { $0.id == sampleID }) {
            return sample
        }

        return sampleDTOs()[0]
    }

    func samplePhotos(sampleID: UUID) async throws -> [SamplePhotoDTO] {
        [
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
        [try await analyzeSample(sampleID: sampleID)]
    }

    func listReports(sampleID: UUID) async throws -> [ReportDTO] {
        [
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
        [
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
        [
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
            createdAt: timestamp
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

import Foundation

struct SamplePersistenceRequest {
    let sample: SampleCreateRequestDTO
    let storedImage: StoredCapturedImage?
    let analysis: AIAnalysisResult?
    let fieldObservation: FieldObservation?
}

struct SamplePersistenceResult: Equatable {
    let sample: SampleDTO
    let photo: SamplePhotoDTO?
    let aiResult: AIResultDTO?
}

protocol GeoLensRepository {
    func listProjects() async throws -> [ProjectDTO]
    func createProject(_ request: ProjectCreateRequestDTO) async throws -> ProjectDTO
    func listSamples(projectID: UUID?) async throws -> [SampleDTO]
    func createSample(_ request: SampleCreateRequestDTO) async throws -> SampleDTO
    func saveSample(_ request: SamplePersistenceRequest) async throws -> SamplePersistenceResult
    func getSample(sampleID: UUID) async throws -> SampleDTO
    func deleteSample(id: UUID) async throws
    func samplePhotos(sampleID: UUID) async throws -> [SamplePhotoDTO]
    func listAIResults(sampleID: UUID) async throws -> [AIResultDTO]
    func listReports(sampleID: UUID) async throws -> [ReportDTO]
    func labResults(sampleID: UUID) async throws -> [LabResultDTO]
    func feedback(sampleID: UUID) async throws -> [FeedbackDTO]
    func analyzeSample(sampleID: UUID) async throws -> AIResultDTO
}

extension GeoLensRepository {
    func aiResults(sampleID: UUID) async throws -> [AIResultDTO] {
        try await listAIResults(sampleID: sampleID)
    }

    func reports(sampleID: UUID) async throws -> [ReportDTO] {
        try await listReports(sampleID: sampleID)
    }
}

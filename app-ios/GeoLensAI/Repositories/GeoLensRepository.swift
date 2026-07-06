import Foundation

protocol GeoLensRepository {
    func listProjects() async throws -> [ProjectDTO]
    func listSamples(projectID: UUID?) async throws -> [SampleDTO]
    func createSample(_ request: SampleCreateRequestDTO) async throws -> SampleDTO
    func getSample(sampleID: UUID) async throws -> SampleDTO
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

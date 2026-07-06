import Foundation

final class RemoteRepository: GeoLensRepository {
    private let apiClient: APIClient

    init(apiClient: APIClient) {
        self.apiClient = apiClient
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

    func getSample(sampleID: UUID) async throws -> SampleDTO {
        try await apiClient.send(.getSample(sampleID), responseType: SampleDTO.self)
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
}

import Foundation

enum HTTPMethod: String {
    case get = "GET"
    case post = "POST"
    case patch = "PATCH"
    case delete = "DELETE"
}

enum APIEndpoint {
    case health
    case appConfig
    case authMe
    case authApple
    case deleteAccount
    case usageMe
    case subscriptionMe
    case activateSubscription
    case restoreSubscription
    case listProjects
    case createProject
    case getProject(UUID)
    case updateProject(UUID)
    case deleteProject(UUID)
    case listSamples(projectID: UUID?)
    case createSample
    case getSample(UUID)
    case updateSample(UUID)
    case deleteSample(UUID)
    case createSamplePhoto(sampleID: UUID)
    case uploadSamplePhoto(sampleID: UUID)
    case listSamplePhotos(sampleID: UUID)
    case deletePhoto(UUID)
    case analyzeSample(sampleID: UUID)
    case analyzeFieldObservation
    case listAIResults(sampleID: UUID)
    case createAIResult(sampleID: UUID)
    case createReport(sampleID: UUID)
    case listReports(sampleID: UUID)
    case createLabResult(sampleID: UUID)
    case listLabResults(sampleID: UUID)
    case createFeedback(sampleID: UUID)
    case listFeedback(sampleID: UUID)

    var method: HTTPMethod {
        switch self {
        case .health, .appConfig, .authMe, .usageMe, .subscriptionMe, .listProjects, .getProject, .listSamples, .getSample,
             .listSamplePhotos, .listAIResults, .listReports, .listLabResults,
             .listFeedback:
            return .get
        case .authApple, .activateSubscription, .restoreSubscription, .createProject, .createSample, .createSamplePhoto, .uploadSamplePhoto, .analyzeSample,
             .analyzeFieldObservation,
             .createAIResult, .createReport, .createLabResult, .createFeedback:
            return .post
        case .updateProject, .updateSample:
            return .patch
        case .deleteAccount, .deleteProject, .deleteSample, .deletePhoto:
            return .delete
        }
    }

    var path: String {
        switch self {
        case .health:
            return "/health"
        case .appConfig:
            return "/config"
        case .authMe:
            return "/auth/me"
        case .authApple:
            return "/auth/apple"
        case .deleteAccount:
            return "/auth/me"
        case .usageMe:
            return "/usage/me"
        case .subscriptionMe:
            return "/subscriptions/me"
        case .activateSubscription:
            return "/subscriptions/activate"
        case .restoreSubscription:
            return "/subscriptions/restore"
        case .listProjects, .createProject:
            return "/projects"
        case .getProject(let id), .updateProject(let id), .deleteProject(let id):
            return "/projects/\(id.uuidString)"
        case .listSamples, .createSample:
            return "/samples"
        case .getSample(let id), .updateSample(let id), .deleteSample(let id):
            return "/samples/\(id.uuidString)"
        case .createSamplePhoto(let sampleID), .listSamplePhotos(let sampleID):
            return "/samples/\(sampleID.uuidString)/photos"
        case .uploadSamplePhoto(let sampleID):
            return "/samples/\(sampleID.uuidString)/photos/upload"
        case .deletePhoto(let id):
            return "/photos/\(id.uuidString)"
        case .analyzeSample(let sampleID):
            return "/samples/\(sampleID.uuidString)/analyze"
        case .analyzeFieldObservation:
            return "/analysis/field-observation"
        case .listAIResults(let sampleID):
            return "/samples/\(sampleID.uuidString)/ai-results"
        case .createAIResult(let sampleID):
            return "/samples/\(sampleID.uuidString)/ai-results"
        case .createReport(let sampleID), .listReports(let sampleID):
            return "/samples/\(sampleID.uuidString)/reports"
        case .createLabResult(let sampleID), .listLabResults(let sampleID):
            return "/samples/\(sampleID.uuidString)/lab-results"
        case .createFeedback(let sampleID), .listFeedback(let sampleID):
            return "/samples/\(sampleID.uuidString)/feedback"
        }
    }

    var queryItems: [URLQueryItem] {
        switch self {
        case .listSamples(let projectID):
            if let projectID {
                return [URLQueryItem(name: "project_id", value: projectID.uuidString)]
            }
            return []
        default:
            return []
        }
    }

    var timeoutInterval: TimeInterval {
        switch self {
        case .analyzeSample, .analyzeFieldObservation:
            return 60
        case .uploadSamplePhoto:
            return 30
        default:
            return 20
        }
    }
}

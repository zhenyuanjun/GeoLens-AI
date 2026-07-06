import Foundation

enum AppDataMode {
    case mock
    case remote
}

struct AppConfiguration {
    let dataMode: AppDataMode
    let backendBaseURL: URL

    static let localMock = AppConfiguration(
        dataMode: .mock,
        backendBaseURL: URL(string: "http://127.0.0.1:8000")!
    )

    static let localBackend = AppConfiguration(
        dataMode: .remote,
        backendBaseURL: URL(string: "http://127.0.0.1:8000")!
    )

    static let current = localMock
}

@MainActor
final class AppEnvironment: ObservableObject {
    let configuration: AppConfiguration
    let repository: any GeoLensRepository

    init(configuration: AppConfiguration = .current) {
        self.configuration = configuration

        switch configuration.dataMode {
        case .mock:
            repository = MockRepository()
        case .remote:
            repository = RemoteRepository(
                apiClient: APIClient(baseURL: configuration.backendBaseURL)
            )
        }
    }
}

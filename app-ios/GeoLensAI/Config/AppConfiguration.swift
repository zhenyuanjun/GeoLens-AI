import Foundation

enum AppDataMode {
    case mock
    case remote
}

enum AppCaptureMode {
    case mock
    case camera
}

enum AppAIAnalyzerMode {
    case mock
    case remote
}

enum BackendEnvironment: String {
    case simulator
    case developmentTunnel
    case production

    static var current: BackendEnvironment {
        #if DEBUG
        #if targetEnvironment(simulator)
        return .simulator
        #else
        return .developmentTunnel
        #endif
        #else
        return .production
        #endif
    }

    var defaultBackendURL: URL? {
        switch self {
        case .simulator:
            return URL(string: "http://127.0.0.1:8010")!
        case .developmentTunnel:
            return nil
        case .production:
            return URL(string: "https://api.geolens.ai")!
        }
    }

    var allowsLocalhost: Bool {
        self == .simulator
    }

    var allowsPlainHTTP: Bool {
        self == .simulator
    }
}

enum AppConfigurationMode: String {
    case localMock
    case localMockCapture
    case localBackend

    init?(environmentValue: String) {
        switch environmentValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "localmock", "mock":
            self = .localMock
        case "localmockcapture", "mockcapture":
            self = .localMockCapture
        case "localbackend", "backend", "remote":
            self = .localBackend
        default:
            return nil
        }
    }
}

struct AppConfiguration {
    let dataMode: AppDataMode
    let captureMode: AppCaptureMode
    let aiAnalyzerMode: AppAIAnalyzerMode
    let backendEnvironment: BackendEnvironment
    let backendBaseURL: URL
    let backendURLSource: String

    static var localMock: AppConfiguration {
        makeConfiguration(
            dataMode: .mock,
            captureMode: defaultCaptureMode,
            aiAnalyzerMode: .mock
        )
    }

    static var localMockCapture: AppConfiguration {
        makeConfiguration(
            dataMode: .mock,
            captureMode: .mock,
            aiAnalyzerMode: .mock
        )
    }

    static var localBackend: AppConfiguration {
        makeConfiguration(
            dataMode: .remote,
            captureMode: defaultCaptureMode,
            aiAnalyzerMode: .remote
        )
    }

    static var current: AppConfiguration {
        switch selectedMode {
        case .localMock:
            return localMock
        case .localMockCapture:
            return localMockCapture
        case .localBackend:
            return localBackend
        }
    }

    private static var selectedMode: AppConfigurationMode {
        let rawMode = ProcessInfo.processInfo.environment["GEOLENS_APP_CONFIGURATION"]?
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if let rawMode,
           let mode = AppConfigurationMode(environmentValue: rawMode) {
            return mode
        }

        return .localBackend
    }

    private static var defaultCaptureMode: AppCaptureMode {
        #if targetEnvironment(simulator)
        return .mock
        #else
        return .camera
        #endif
    }

    private static func makeConfiguration(
        dataMode: AppDataMode,
        captureMode: AppCaptureMode,
        aiAnalyzerMode: AppAIAnalyzerMode
    ) -> AppConfiguration {
        let backendEnvironment = BackendEnvironment.current
        let endpoint = BackendEndpoint.resolve(for: backendEnvironment)
        return AppConfiguration(
            dataMode: dataMode,
            captureMode: captureMode,
            aiAnalyzerMode: aiAnalyzerMode,
            backendEnvironment: backendEnvironment,
            backendBaseURL: endpoint.url,
            backendURLSource: endpoint.source
        )
    }
}

private struct BackendEndpoint {
    private static let backendURLKey = "GEOLENS_BACKEND_URL"
    private static let backendURLPlistKey = "GeoLensBackendURL"

    let url: URL
    let source: String

    static func resolve(for environment: BackendEnvironment) -> BackendEndpoint {
        if let endpoint = configuredEndpoint(for: environment) {
            return endpoint
        }

        if let defaultBackendURL = environment.defaultBackendURL {
            return BackendEndpoint(url: defaultBackendURL, source: "\(environment.rawValue) default")
        }

        fatalError(
            """
            [GeoLensAI] Missing backend URL for \(environment.rawValue).
            Set \(backendURLKey) to an HTTPS backend URL in app-ios/Development.xcconfig or the GeoLensAI scheme Run environment.
            Example: \(backendURLKey)=https://xxxxx.trycloudflare.com
            """
        )
    }

    private static func configuredEndpoint(for environment: BackendEnvironment) -> BackendEndpoint? {
        guard let configuredValue = firstConfiguredBackendURLValue() else {
            return nil
        }

        guard let url = makeBackendURL(configuredValue.value) else {
            fatalError(
                """
                [GeoLensAI] Invalid \(backendURLKey): \(configuredValue.value)
                \(backendURLKey) must be a valid http(s) URL with a host.
                """
            )
        }

        validate(url: url, rawValue: configuredValue.value, environment: environment)
        return BackendEndpoint(url: url, source: "\(configuredValue.source) \(configuredValue.key)")
    }

    private static func firstConfiguredBackendURLValue() -> (value: String, key: String, source: String)? {
        if let environmentValue = cleanURLString(ProcessInfo.processInfo.environment[backendURLKey]) {
            return (environmentValue, backendURLKey, "env")
        }

        if let plistValue = cleanURLString(Bundle.main.object(forInfoDictionaryKey: backendURLPlistKey) as? String) {
            return (plistValue, backendURLPlistKey, "Info.plist")
        }

        return nil
    }

    private static func cleanURLString(_ rawValue: String?) -> String? {
        guard let value = rawValue?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty,
              !value.contains("$("),
              !value.contains("YOUR_") else {
            return nil
        }

        return value
    }

    private static func makeBackendURL(_ value: String) -> URL? {
        guard let url = URL(string: value),
              let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              url.host != nil else {
            return nil
        }

        return url
    }

    private static func validate(url: URL, rawValue: String, environment: BackendEnvironment) {
        if !environment.allowsLocalhost && isLocalhost(url) {
            fatalError(
                """
                [GeoLensAI] \(backendURLKey) cannot use localhost or 127.0.0.1 for \(environment.rawValue).
                Use an HTTPS development tunnel URL such as https://xxxxx.trycloudflare.com.
                Current value: \(rawValue)
                """
            )
        }

        let scheme = url.scheme?.lowercased()
        if scheme == "http" && (!environment.allowsPlainHTTP || !isLocalhost(url)) {
            fatalError(
                """
                [GeoLensAI] \(backendURLKey) must use HTTPS for \(environment.rawValue).
                Plain HTTP is only allowed for simulator localhost.
                Use a development tunnel URL such as https://xxxxx.trycloudflare.com or a production URL such as https://api.geolens.ai.
                Current value: \(rawValue)
                """
            )
        }
    }

    private static func isLocalhost(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else {
            return false
        }

        return host == "localhost" || host == "127.0.0.1" || host == "::1"
    }
}

@MainActor
final class AppEnvironment: ObservableObject {
    let configuration: AppConfiguration
    let repository: any GeoLensRepository
    let imageStorageService: ImageStorageService
    let fieldObservationStore: FieldObservationStore
    private let apiClient: APIClient

    init(configuration: AppConfiguration = .current) {
        self.configuration = configuration
        apiClient = APIClient(baseURL: configuration.backendBaseURL)
        imageStorageService = ImageStorageService()
        fieldObservationStore = FieldObservationStore()

        switch configuration.dataMode {
        case .mock:
            repository = MockRepository()
        case .remote:
            repository = RemoteRepository(apiClient: apiClient)
        }
    }

    func makeCaptureProvider() -> any CaptureProvider {
        switch configuration.captureMode {
        case .mock:
            return MockCaptureProvider()
        case .camera:
            return AVCaptureProvider()
        }
    }

    func makeAIAnalyzer() -> any AIAnalyzer {
        switch configuration.aiAnalyzerMode {
        case .mock:
            return MockAIAnalyzer()
        case .remote:
            return RemoteAIAnalyzer(apiClient: apiClient)
        }
    }
}

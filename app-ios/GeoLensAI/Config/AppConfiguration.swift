import Foundation

enum LegalLinks {
    static let privacyPolicy = URL(string: "https://geolens-ai.com/privacy")!
    static let termsOfService = URL(string: "https://geolens-ai.com/terms")!
}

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
    case development
    case production

    static var current: BackendEnvironment {
        #if DEBUG
        #if targetEnvironment(simulator)
        return .simulator
        #else
        return .development
        #endif
        #else
        return .production
        #endif
    }

    var defaultBackendURL: URL? {
        switch self {
        case .simulator:
            return URL(string: "http://127.0.0.1:8010")!
        case .development:
            return nil
        case .production:
            return URL(string: "https://geolens-ai.onrender.com")!
        }
    }

    var allowsLocalhost: Bool {
        self == .simulator
    }

    var allowsPlainHTTP: Bool {
        self != .production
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
    let appleSignInEnabled: Bool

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
            backendURLSource: endpoint.source,
            appleSignInEnabled: BundleFlag.bool(forInfoDictionaryKey: "GeoLensAppleSignInEnabled")
        )
    }
}

private enum BundleFlag {
    static func bool(forInfoDictionaryKey key: String) -> Bool {
        guard let rawValue = Bundle.main.object(forInfoDictionaryKey: key) else {
            return false
        }

        if let boolValue = rawValue as? Bool {
            return boolValue
        }

        guard let stringValue = rawValue as? String else {
            return false
        }

        switch stringValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "1", "true", "yes":
            return true
        default:
            return false
        }
    }
}

private struct BackendEndpoint {
    private static let backendURLKey = "GEOLENS_BACKEND_URL"
    private static let backendURLPlistKey = "GeoLensBackendURL"

    let url: URL
    let source: String

    static func resolve(for environment: BackendEnvironment) -> BackendEndpoint {
        // Production is deliberately immutable. This prevents an archive from
        // inheriting a developer xcconfig, launch argument, or stale plist URL.
        if environment == .production {
            let url = URL(string: "https://geolens-ai.onrender.com")!
            return BackendEndpoint(url: url, source: "production fixed")
        }

        if let endpoint = configuredEndpoint(for: environment) {
            return endpoint
        }

        if let defaultBackendURL = environment.defaultBackendURL {
            return BackendEndpoint(url: defaultBackendURL, source: "\(environment.rawValue) default")
        }

        fatalError(
            """
            [GeoLensAI] Missing backend URL for \(environment.rawValue).
            Set \(backendURLKey) to the URL generated in app-ios/Development.xcconfig.
            Example: \(backendURLKey)=https://development-backend.example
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
                Use a private LAN URL or an HTTPS development endpoint.
                Current value: \(rawValue)
                """
            )
        }

        let scheme = url.scheme?.lowercased()
        if scheme == "http"
            && (!environment.allowsPlainHTTP || (!isLocalhost(url) && !isPrivateLANAddress(url))) {
            fatalError(
                """
                [GeoLensAI] \(backendURLKey) must use HTTPS for \(environment.rawValue).
                Plain HTTP is allowed only for simulator localhost or a private LAN address in development.
                Use a private LAN URL or an HTTPS development endpoint.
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

    private static func isPrivateLANAddress(_ url: URL) -> Bool {
        guard let host = url.host else {
            return false
        }

        let octets = host.split(separator: ".").compactMap { Int($0) }
        guard octets.count == 4,
              octets.allSatisfy({ (0...255).contains($0) }) else {
            return false
        }

        return octets[0] == 10
            || (octets[0] == 172 && (16...31).contains(octets[1]))
            || (octets[0] == 192 && octets[1] == 168)
    }
}

@MainActor
final class AppEnvironment: ObservableObject {
    let configuration: AppConfiguration
    let repository: any GeoLensRepository
    let imageStorageService: ImageStorageService
    let fieldObservationStore: FieldObservationStore
    let accountSession: AccountSession
    let accountService: AccountService
    let subscriptionManager: SubscriptionManager
    let imageLoader: AuthenticatedImageLoader
    private let apiClient: APIClient

    init(configuration: AppConfiguration = .current) {
        self.configuration = configuration
        accountSession = AccountSession()
        apiClient = APIClient(baseURL: configuration.backendBaseURL, identityProvider: accountSession)
        imageLoader = AuthenticatedImageLoader(apiClient: apiClient)
        accountService = AccountService(apiClient: apiClient, accountSession: accountSession)
        subscriptionManager = SubscriptionManager(accountService: accountService)
        imageStorageService = ImageStorageService()
        fieldObservationStore = FieldObservationStore()

        Self.logDebugDiagnostics(configuration: configuration)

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
            return RemoteAIAnalyzer(apiClient: apiClient, accountService: accountService)
        }
    }

    private static func logDebugDiagnostics(configuration: AppConfiguration) {
        print("[GeoLensAI] configuration=\(configuration.backendEnvironment.rawValue) backend=\(configuration.backendBaseURL.absoluteString) source=\(configuration.backendURLSource)")
        print("[GeoLensAI] appleSignInEnabled=\(configuration.appleSignInEnabled)")
        print("[GeoLensAI] billing is controlled by backend /config and remains disabled for RC testing unless explicitly changed server-side.")
    }
}

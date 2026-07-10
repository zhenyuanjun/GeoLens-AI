import SwiftUI

@main
struct GeoLensAIApp: App {
    init() {
        #if DEBUG
        let configuration = AppConfiguration.current
        print("[GeoLensAI] Backend URL: \(configuration.backendBaseURL.absoluteString) (\(configuration.backendEnvironment.rawValue), \(configuration.backendURLSource))")
        #endif
    }

    var body: some Scene {
        WindowGroup {
            AppRootView()
        }
    }
}

import SwiftUI

enum AppTab: Hashable {
    case home
    case scan
    case analysis
    case samples
    case reports
}

@MainActor
final class AppNavigation: ObservableObject {
    @Published var selectedTab: AppTab = .home
    @Published var sampleDestination: SamplePreview?

    func openSample(_ sample: SamplePreview) {
        sampleDestination = sample
        selectedTab = .samples
    }
}

struct AppRootView: View {
    @StateObject private var environment = AppEnvironment()
    @StateObject private var navigation = AppNavigation()
    @StateObject private var scanSessionStore = ScanSessionStore()
    @StateObject private var saveSampleDraftStore = SaveSampleDraftStore()

    var body: some View {
        TabView(selection: $navigation.selectedTab) {
            NavigationStack {
                HomeView()
            }
            .tabItem {
                Label("Home", systemImage: "house")
            }
            .tag(AppTab.home)

            NavigationStack {
                CaptureView()
            }
            .tabItem {
                Label("Scan", systemImage: "viewfinder")
            }
            .tag(AppTab.scan)

            NavigationStack {
                AIWorkbenchView()
            }
            .tabItem {
                Label("Analysis", systemImage: "sparkles")
            }
            .tag(AppTab.analysis)

            NavigationStack {
                SamplesListView()
            }
            .tabItem {
                Label("Samples", systemImage: "tray.full")
            }
            .tag(AppTab.samples)

            NavigationStack {
                ReportsDashboardView()
            }
            .tabItem {
                Label("Reports", systemImage: "doc.richtext")
            }
            .tag(AppTab.reports)
        }
        .tint(.teal)
        .environmentObject(environment)
        .environmentObject(navigation)
        .environmentObject(scanSessionStore)
        .environmentObject(saveSampleDraftStore)
    }
}

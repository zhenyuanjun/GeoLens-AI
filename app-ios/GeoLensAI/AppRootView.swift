import SwiftUI

struct AppRootView: View {
    @StateObject private var environment = AppEnvironment()
    @StateObject private var scanSessionStore = ScanSessionStore()
    @StateObject private var saveSampleDraftStore = SaveSampleDraftStore()

    var body: some View {
        TabView {
            NavigationStack {
                HomeView()
            }
            .tabItem {
                Label("Home", systemImage: "house")
            }

            NavigationStack {
                CaptureView()
            }
            .tabItem {
                Label("Scan", systemImage: "viewfinder")
            }

            NavigationStack {
                AIWorkbenchView()
            }
            .tabItem {
                Label("AI", systemImage: "sparkles")
            }

            NavigationStack {
                SamplesListView()
            }
            .tabItem {
                Label("Samples", systemImage: "tray.full")
            }

            NavigationStack {
                ReportsDashboardView()
            }
            .tabItem {
                Label("Reports", systemImage: "doc.richtext")
            }
        }
        .tint(.teal)
        .environmentObject(environment)
        .environmentObject(scanSessionStore)
        .environmentObject(saveSampleDraftStore)
    }
}

import SwiftUI

struct AppRootView: View {
    @StateObject private var environment = AppEnvironment()

    var body: some View {
        TabView {
            NavigationStack {
                HomeView()
            }
            .tabItem {
                Label("Home", systemImage: "house")
            }

            NavigationStack {
                SamplesListView()
            }
            .tabItem {
                Label("Samples", systemImage: "tray.full")
            }

            NavigationStack {
                NewSampleView()
            }
            .tabItem {
                Label("New", systemImage: "plus.circle")
            }

            NavigationStack {
                CaptureView(sample: MockData.samples[0])
            }
            .tabItem {
                Label("Capture", systemImage: "camera.viewfinder")
            }

            NavigationStack {
                SettingsView()
            }
            .tabItem {
                Label("Settings", systemImage: "gearshape")
            }
        }
        .tint(.teal)
        .environmentObject(environment)
    }
}

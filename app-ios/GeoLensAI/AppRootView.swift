import SwiftUI

enum AppTab: Hashable {
    case home
    case scan
    case analysis
    case samples
    case reports
    case account

    var title: String {
        switch self {
        case .home:
            return "Home"
        case .scan:
            return "Scan"
        case .analysis:
            return "Analysis"
        case .samples:
            return "Samples"
        case .reports:
            return "Reports"
        case .account:
            return "Account"
        }
    }

    var systemImage: String {
        switch self {
        case .home:
            return "house"
        case .scan:
            return "viewfinder"
        case .analysis:
            return "sparkles"
        case .samples:
            return "tray.full"
        case .reports:
            return "doc.richtext"
        case .account:
            return "person.crop.circle"
        }
    }

    static let visibleTabs: [AppTab] = [.home, .scan, .analysis, .samples, .reports, .account]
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
        VStack(spacing: 0) {
            Group {
                switch navigation.selectedTab {
                case .home:
                    NavigationStack { HomeView() }
                case .scan:
                    NavigationStack { CaptureView() }
                case .analysis:
                    NavigationStack { AIWorkbenchView() }
                case .samples:
                    NavigationStack { SamplesListView() }
                case .reports:
                    NavigationStack { ReportsDashboardView() }
                case .account:
                    NavigationStack { AccountView() }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            AppBottomBar(selectedTab: $navigation.selectedTab)
        }
        .tint(.teal)
        .environmentObject(environment)
        .environmentObject(navigation)
        .environmentObject(scanSessionStore)
        .environmentObject(saveSampleDraftStore)
        .task {
            if environment.configuration.appleSignInEnabled {
                await environment.accountService.validateStoredAppleCredentialState()
            }
        }
    }
}

private struct AppBottomBar: View {
    @Binding var selectedTab: AppTab

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.visibleTabs, id: \.self) { tab in
                Button {
                    selectedTab = tab
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.systemImage)
                            .font(.body.weight(selectedTab == tab ? .semibold : .regular))
                        Text(tab.title)
                            .font(.caption2.weight(selectedTab == tab ? .semibold : .regular))
                            .lineLimit(1)
                    }
                    .foregroundStyle(selectedTab == tab ? Color.teal : Color.secondary)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .accessibilityHint("Opens \(tab.title)")
                .accessibilityAddTraits(selectedTab == tab ? [.isButton, .isSelected] : .isButton)
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(.regularMaterial)
        .overlay(alignment: .top) {
            Divider()
        }
    }
}

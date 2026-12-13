import SwiftUI

struct RootNavigationView: View {
    enum RootTab: Hashable {
        case dashboard
        case focus
        case workspace
        case lectures
        case dsa
    }

    let environment: AppEnvironment
    @State private var selectedTab: RootTab = .dashboard
    @State private var isOnboardingPresented = false

    var body: some View {
        VStack(spacing: 0) {
            if let startupError = environment.startupErrorMessage {
                Text(startupError)
                    .font(.caption)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.red.opacity(0.9))
            }

            TabView(selection: $selectedTab) {
                NavigationStack {
                    DashboardView(
                        viewModel: environment.dashboardViewModel,
                        sessionViewModel: environment.focusSessionViewModel,
                        appearanceStore: environment.appearanceStore,
                        cloudSyncViewModel: environment.cloudSyncViewModel,
                        watchStatusViewModel: environment.watchStatusViewModel,
                        blockingViewModel: environment.viewModel,
                        loadDiagnostics: { await environment.loadLocalDiagnostics() },
                        onClearLocalData: { await environment.clearAllLocalData() },
                        onOpenFocusTab: { selectedTab = .focus },
                        onOpenWorkspaceTab: { selectedTab = .workspace },
                        onOpenLecturesTab: { selectedTab = .lectures },
                        onOpenDSATab: { selectedTab = .dsa }
                    )
                }
                .tabItem {
                    Label("Today", systemImage: "chart.bar.doc.horizontal")
                }
                .tag(RootTab.dashboard)

                NavigationStack {
                    FocusSessionView(
                        viewModel: environment.focusSessionViewModel,
                        blockingViewModel: environment.viewModel,
                        appearanceStore: environment.appearanceStore,
                        cloudSyncViewModel: environment.cloudSyncViewModel,
                        watchStatusViewModel: environment.watchStatusViewModel,
                        loadDiagnostics: { await environment.loadLocalDiagnostics() },
                        onClearLocalData: { await environment.clearAllLocalData() }
                    )
                }
                .tabItem {
                    Label("Focus", systemImage: "timer")
                }
                .tag(RootTab.focus)

                NavigationStack {
                    StudyWorkspaceHubView(
                        subjectsViewModel: environment.subjectsViewModel,
                        boardsHubViewModel: environment.boardsHubViewModel
                    )
                }
                .tabItem {
                    Label("Workspace", systemImage: "books.vertical")
                }
                .tag(RootTab.workspace)

                NavigationStack {
                    LecturesListView(viewModel: environment.lecturesViewModel)
                }
                .tabItem {
                    Label("Lectures", systemImage: "play.rectangle")
                }
                .tag(RootTab.lectures)

                NavigationStack {
                    DSASheetsView(viewModel: environment.dsaSheetsViewModel)
                }
                .tabItem {
                    Label("DSA", systemImage: "point.3.connected.trianglepath.dotted")
                }
                .tag(RootTab.dsa)
            }
        }
        .preferredColorScheme(environment.appearanceStore.preferredColorScheme)
        .tint(environment.appearanceStore.accentColor)
        .environment(\.focusAccentColor, environment.appearanceStore.accentColor)
        .applyFocusFontScale(environment.appearanceStore.fontScale)
        .onAppear {
            if !environment.appearanceStore.hasCompletedOnboarding {
                isOnboardingPresented = true
            }
        }
        .onChange(of: environment.appearanceStore.hasCompletedOnboarding) { _, completed in
            guard !completed else { return }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(400))
                if !environment.appearanceStore.hasCompletedOnboarding {
                    isOnboardingPresented = true
                }
            }
        }
        .sheet(isPresented: $isOnboardingPresented) {
            OnboardingSheet(
                appearanceStore: environment.appearanceStore,
                dashboardViewModel: environment.dashboardViewModel,
                blockingViewModel: environment.viewModel
            )
        }
        .onOpenURL { url in
            guard url.scheme?.lowercased() == "focus" else { return }
            switch url.host?.lowercased() {
            case "focus":
                selectedTab = .focus
            case "today", "dashboard":
                selectedTab = .dashboard
            case "workspace":
                selectedTab = .workspace
            case "lectures":
                selectedTab = .lectures
            case "dsa":
                selectedTab = .dsa
            default:
                break
            }
        }
    }
}

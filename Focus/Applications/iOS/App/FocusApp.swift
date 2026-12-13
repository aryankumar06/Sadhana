import SwiftUI

@main
struct FocusApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var environment = AppEnvironment.live()

    var body: some Scene {
        WindowGroup {
            if AppEnvironment.isHostingTests {
                Color.clear
            } else {
                RootNavigationView(environment: environment)
            }
        }
        .onChange(of: scenePhase, initial: true) { _, newPhase in
            guard newPhase == .active, !AppEnvironment.isHostingTests else { return }
            let viewModel = environment.viewModel
            let sessionViewModel = environment.focusSessionViewModel
            let dashboardViewModel = environment.dashboardViewModel
            let cloudSyncViewModel = environment.cloudSyncViewModel
            let watchStatusViewModel = environment.watchStatusViewModel
            Task {
                await viewModel.onSceneBecameActive()
                await sessionViewModel.onSceneBecameActive()
                await dashboardViewModel.load()
                await cloudSyncViewModel.syncNow()
                await watchStatusViewModel.pushContextNow()
            }
        }
    }
}

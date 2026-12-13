import SwiftUI
import UIKit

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
            guard !AppEnvironment.isHostingTests else { return }
            if newPhase == .active {
                let viewModel = environment.viewModel
                let sessionViewModel = environment.focusSessionViewModel
                let dashboardViewModel = environment.dashboardViewModel
                let cloudSyncViewModel = environment.cloudSyncViewModel
                let watchStatusViewModel = environment.watchStatusViewModel
                Task {
                    await viewModel.onSceneBecameActive()
                    await sessionViewModel.onSceneBecameActive()
                    await dashboardViewModel.load()
                    await dashboardViewModel.refreshBoards()
                    await cloudSyncViewModel.syncNow()
                    await watchStatusViewModel.pushContextNow()
                }
            } else if newPhase == .background {
                let cloudSyncViewModel = environment.cloudSyncViewModel
                Task { @MainActor in
                    let token = BackgroundSyncTaskToken()
                    token.begin()
                    await cloudSyncViewModel.syncNow()
                    token.end()
                }
            }
        }
    }
}

@MainActor
private final class BackgroundSyncTaskToken {
    private var identifier: UIBackgroundTaskIdentifier = .invalid

    func begin() {
        identifier = UIApplication.shared.beginBackgroundTask(withName: "FocusCloudSync") { [weak self] in
            Task { @MainActor in
                self?.end()
            }
        }
    }

    func end() {
        guard identifier != .invalid else { return }
        let current = identifier
        identifier = .invalid
        UIApplication.shared.endBackgroundTask(current)
    }
}

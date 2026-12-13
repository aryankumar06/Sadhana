import FocusCore
import SwiftUI

@main
struct FocusMacApp: App {
    @State private var environment = MacAppEnvironment.live()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup("Focus") {
            MacRootView(environment: environment)
                .preferredColorScheme(environment.appearanceStore.preferredColorScheme)
                .tint(environment.appearanceStore.accentColor)
                .environment(\.focusAccentColor, environment.appearanceStore.accentColor)
                .applyFocusFontScale(environment.appearanceStore.fontScale)
                .frame(minWidth: 680, minHeight: 500)
                .task {
                    await environment.performInitialLoadIfNeeded()
                }
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .active {
                        Task {
                            await environment.refreshOnWindowActivated()
                        }
                    }
                }
        }
        .defaultSize(width: 1120, height: 740)
        .commands {
            CommandMenu("Study") {
                Button("Sync with iCloud Now") {
                    Task { await environment.syncAllNow() }
                }
                .keyboardShortcut("r", modifiers: .command)

                Divider()

                Button("Start 25m Pomodoro") {
                    Task {
                        environment.sessionViewModel.blockDistractions = false
                        await environment.sessionViewModel.startQuickPomodoro()
                        await environment.dashboardViewModel.load()
                    }
                }
                .keyboardShortcut("p", modifiers: [.command, .shift])
                .disabled(environment.sessionViewModel.activeSession != nil)
            }
        }
    }
}

import FocusCore
import SwiftUI

/// Compatibility sheet entrypoint delegating to the full multi-tab `SettingsView`.
struct FocusSettingsSheet: View {
    let settings: FocusSettingsDTO
    let initialTab: SettingsView.Tab
    let appearanceStore: AppAppearanceStore
    let cloudSyncViewModel: CloudSyncStatusViewModel?
    let watchStatusViewModel: WatchStatusViewModel?
    let blockingViewModel: FocusPoCViewModel?
    let loadDiagnostics: (() async -> SettingsView.LocalDiagnosticsSummary)?
    let onClearLocalData: (() async -> String?)?
    let onSave: (FocusSettingsDTO) -> Void

    init(
        settings: FocusSettingsDTO,
        initialTab: SettingsView.Tab = .appearance,
        appearanceStore: AppAppearanceStore? = nil,
        cloudSyncViewModel: CloudSyncStatusViewModel? = nil,
        watchStatusViewModel: WatchStatusViewModel? = nil,
        blockingViewModel: FocusPoCViewModel? = nil,
        loadDiagnostics: (() async -> SettingsView.LocalDiagnosticsSummary)? = nil,
        onClearLocalData: (() async -> String?)? = nil,
        onSave: @escaping (FocusSettingsDTO) -> Void
    ) {
        self.settings = settings
        self.initialTab = initialTab
        self.appearanceStore = appearanceStore ?? AppAppearanceStore(initialMode: settings.appearanceMode)
        self.cloudSyncViewModel = cloudSyncViewModel
        self.watchStatusViewModel = watchStatusViewModel
        self.blockingViewModel = blockingViewModel
        self.loadDiagnostics = loadDiagnostics
        self.onClearLocalData = onClearLocalData
        self.onSave = onSave
    }

    var body: some View {
        SettingsView(
            settings: settings,
            initialTab: initialTab,
            appearanceStore: appearanceStore,
            cloudSyncViewModel: cloudSyncViewModel,
            watchStatusViewModel: watchStatusViewModel,
            blockingViewModel: blockingViewModel,
            loadDiagnostics: loadDiagnostics,
            onClearLocalData: onClearLocalData
        ) { updated in
            onSave(updated)
        }
    }
}

import FocusCore
import Foundation
import ManagedSettings

/// Scope-isolated ManagedSettings shield enforcer so clearing `.studySession`
/// never removes overlapping `.schedule(UUID)` or `.manualPoC` shields.
actor ScopedManagedSettingsEnforcer: ScopedShieldEnforcing {
    private let selectionStore: any FamilySelectionStoring

    init(selectionStore: any FamilySelectionStoring) {
        self.selectionStore = selectionStore
    }

    func applyShields(scope: EnforcementScope) async throws {
        let selection = try await selectionStore.loadSelection()
        let store = ManagedSettingsShieldService.store(for: scope)
        try ManagedSettingsShieldService.applySelection(selection, to: store)
    }

    func clearShields(scope: EnforcementScope) async throws {
        let store = ManagedSettingsShieldService.store(for: scope)
        store.clearAllSettings()
    }

    func hasActiveShields(scope: EnforcementScope) async -> Bool {
        let store = ManagedSettingsShieldService.store(for: scope)
        return ManagedSettingsShieldService.hasActiveShields(in: store)
    }
}

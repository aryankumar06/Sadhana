import FamilyControls
import FocusCore
import Foundation
import ManagedSettings

/// Applies and clears the owner's app/category/website shields using a dedicated, named `ManagedSettingsStore`.
///
/// The `.default` store is never touched, so Focus can only ever remove restrictions that Focus itself applied.
actor ManagedSettingsShieldService: ShieldEnforcing {
    static let storeName = "focus.manual.poc"

    private let store: ManagedSettingsStore
    private let selectionStore: any FamilySelectionStoring

    init(selectionStore: any FamilySelectionStoring, storeName: String = ManagedSettingsShieldService.storeName) {
        self.selectionStore = selectionStore
        self.store = ManagedSettingsStore(named: ManagedSettingsStore.Name(storeName))
    }

    func applyShields() async throws {
        let selection = try await selectionStore.loadSelection()
        try Self.applySelection(selection, to: store)
    }

    func clearShields() async throws {
        store.clearAllSettings()
    }

    func hasActiveShields() async -> Bool {
        Self.hasActiveShields(in: store)
    }

    static func store(for scope: EnforcementScope) -> ManagedSettingsStore {
        ManagedSettingsStore(named: ManagedSettingsStore.Name(scope.storeName))
    }

    static func applySelection(
        _ selection: FamilyActivitySelection,
        to store: ManagedSettingsStore
    ) throws {
        let applications = selection.applicationTokens
        let categories = selection.categoryTokens
        let webDomains = selection.webDomainTokens

        guard !(applications.isEmpty && categories.isEmpty && webDomains.isEmpty) else {
            throw FocusError.emptyAppSelection
        }

        // Assigning the full value each time keeps repeated calls idempotent.
        store.shield.applications = applications.isEmpty ? nil : applications
        store.shield.applicationCategories = categories.isEmpty ? nil : .specific(categories)
        store.shield.webDomains = webDomains.isEmpty ? nil : webDomains
    }

    static func hasActiveShields(in store: ManagedSettingsStore) -> Bool {
        if let applications = store.shield.applications, !applications.isEmpty {
            return true
        }
        if let policy = store.shield.applicationCategories {
            switch policy {
            case let .specific(tokens, _):
                if !tokens.isEmpty { return true }
            case .all:
                return true
            case .none:
                break
            @unknown default:
                return true
            }
        }
        if let webDomains = store.shield.webDomains, !webDomains.isEmpty {
            return true
        }
        return false
    }
}

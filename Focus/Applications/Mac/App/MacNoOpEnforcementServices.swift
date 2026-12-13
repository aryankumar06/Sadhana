import FocusCore
import Foundation

/// Safe macOS replacement for Screen Time authorization.
/// App blocking stays exclusively on iPhone; Mac never requests FamilyControls.
struct MacNoOpAuthorizer: FamilyControlsAuthorizing {
    func currentAuthorizationState() async -> AuthorizationState {
        .unavailable(reason: "App blocking stays on iPhone.")
    }

    func requestIndividualAuthorization() async throws -> AuthorizationState {
        .unavailable(reason: "App blocking stays on iPhone.")
    }

    func authorizationStateStream() -> AsyncStream<AuthorizationState> {
        AsyncStream { continuation in
            continuation.yield(.unavailable(reason: "App blocking stays on iPhone."))
            continuation.finish()
        }
    }
}

/// Safe macOS replacement for local FamilyActivitySelection persistence.
struct MacNoOpSelectionStore: AppSelectionPersisting {
    func loadSelectionSummary() async throws -> (summary: LocalSelectionSummary, storage: StorageLocation) {
        (
            LocalSelectionSummary.empty(),
            .localFallback(reason: "App blocking selections remain on iPhone.")
        )
    }

    func clearSelection() async throws {}
}

/// Safe macOS replacement for ManagedSettings enforcement.
struct MacNoOpShieldEnforcer: ScopedShieldEnforcing {
    func applyShields(scope: EnforcementScope) async throws {}
    func clearShields(scope: EnforcementScope) async throws {}
    func hasActiveShields(scope: EnforcementScope) async -> Bool { false }
}

/// Safe macOS replacement for DeviceActivity schedule registration.
struct MacNoOpScheduleMonitor: DeviceActivityScheduleMonitoring {
    func syncSchedules(_ schedules: [FocusScheduleDTO]) async throws {}
}

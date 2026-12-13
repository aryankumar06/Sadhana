import FocusCore
import Foundation
import Observation

/// Truthful iCloud synchronization presentation state for Settings.
@MainActor
@Observable
final class CloudSyncStatusViewModel {
    private(set) var status: CloudSyncStatus = .idle(lastSyncedAt: nil)
    private(set) var lastSyncedAt: Date?
    private(set) var pendingCount = 0
    private(set) var isQuotaPaused = false
    private(set) var isSyncing = false

    @ObservationIgnored private let coordinator: CloudSyncCoordinator
    @ObservationIgnored private let onDidSyncRemoteChanges: (@MainActor () async -> Void)?

    init(
        coordinator: CloudSyncCoordinator,
        onDidSyncRemoteChanges: (@MainActor () async -> Void)? = nil
    ) {
        self.coordinator = coordinator
        self.onDidSyncRemoteChanges = onDidSyncRemoteChanges
    }

    func refreshStatus() async {
        let snapshot = await coordinator.currentState()
        apply(snapshot)
    }

    func syncNow() async {
        isSyncing = true
        defer { isSyncing = false }

        let snapshot = if isQuotaPaused {
            await coordinator.resetQuotaPauseAndSync()
        } else {
            await coordinator.syncNow()
        }
        apply(snapshot)
        if case .idle = snapshot.status {
            await onDidSyncRemoteChanges?()
        }
    }

    /// Used by unit tests and previews to verify truthful presentation of every status case.
    func apply(_ snapshot: CloudSyncStateSnapshot) {
        status = snapshot.status
        lastSyncedAt = snapshot.lastSuccessfulSyncAt
        pendingCount = snapshot.pendingRecordNames.count
        isQuotaPaused = snapshot.isQuotaPaused
    }
}

import Foundation

/// Coordinates personal Screen Time authorization, local selection state, and idempotent shield enforcement.
/// Enforces persistence-before-enforcement and deterministic reconciliation across relaunches and revocations.
public actor FocusBlockingCoordinator {
    private let authorizer: any FamilyControlsAuthorizing
    private let selectionStore: any AppSelectionPersisting
    private let shieldEnforcer: any ShieldEnforcing
    private let snapshotStore: any EnforcementSnapshotStoring
    private let clock: any FocusClock

    public private(set) var currentState: FocusPoCState = .initial

    public init(
        authorizer: any FamilyControlsAuthorizing,
        selectionStore: any AppSelectionPersisting,
        shieldEnforcer: any ShieldEnforcing,
        snapshotStore: any EnforcementSnapshotStoring,
        clock: any FocusClock = SystemFocusClock()
    ) {
        self.authorizer = authorizer
        self.selectionStore = selectionStore
        self.shieldEnforcer = shieldEnforcer
        self.snapshotStore = snapshotStore
        self.clock = clock
    }

    /// Reads current authorization, persisted selection, persisted enforcement snapshot, and live shield state,
    /// then deterministically reconciles any mismatch.
    public func refreshAndReconcile() async -> FocusPoCState {
        let authState = await authorizer.currentAuthorizationState()
        return await reconcile(
            authorizationState: authState,
            explicitError: nil,
            reportIdleRevocation: false
        )
    }

    /// Requests individual authorization, reconciles system state, and explicitly surfaces any error.
    public func requestAuthorization() async -> FocusPoCState {
        do {
            let resultingState = try await authorizer.requestIndividualAuthorization()
            let explicitError: FocusError?
            switch resultingState {
            case .approved, .notDetermined:
                explicitError = nil
            case .denied:
                explicitError = .authorizationDenied
            case let .unavailable(reason):
                explicitError = .authorizationUnavailable(reason)
            case let .failed(message):
                explicitError = .authorizationFailed(message)
            }
            return await reconcile(
                authorizationState: resultingState,
                explicitError: explicitError,
                reportIdleRevocation: false
            )
        } catch {
            let mappedError = mapAuthorizationError(error)
            let resultingState = await resolveAuthorizationState(after: mappedError)
            return await reconcile(
                authorizationState: resultingState,
                explicitError: mappedError,
                reportIdleRevocation: false
            )
        }
    }

    /// Validates authorization and non-empty selection, persists active intent BEFORE applying shields,
    /// and rolls back the snapshot if shield enforcement fails. Idempotent when already active and shielded.
    public func startBlocking() async -> FocusPoCState {
        let authState = await authorizer.currentAuthorizationState()

        let selectionSummary: LocalSelectionSummary
        let selectionStorage: StorageLocation
        do {
            let loaded = try await selectionStore.loadSelectionSummary()
            selectionSummary = loaded.summary
            selectionStorage = loaded.storage
        } catch {
            let hasActiveShields = await shieldEnforcer.hasActiveShields()
            return commit(
                FocusPoCState(
                    authorizationState: authState,
                    selectionSummary: currentState.selectionSummary,
                    isBlockingActive: hasActiveShields,
                    blockingStartedAt: hasActiveShields ? currentState.blockingStartedAt : nil,
                    selectionStorage: currentState.selectionStorage,
                    lastReconciliation: .none,
                    lastError: mapPersistenceError(error)
                )
            )
        }

        let existingSnapshot: EnforcementSnapshot?
        do {
            existingSnapshot = try await snapshotStore.loadSnapshot()
        } catch {
            let hasActiveShields = await shieldEnforcer.hasActiveShields()
            return commit(
                FocusPoCState(
                    authorizationState: authState,
                    selectionSummary: selectionSummary,
                    isBlockingActive: hasActiveShields,
                    blockingStartedAt: hasActiveShields ? currentState.blockingStartedAt : nil,
                    selectionStorage: selectionStorage,
                    lastReconciliation: .none,
                    lastError: mapPersistenceError(error)
                )
            )
        }

        let hasActiveShields = await shieldEnforcer.hasActiveShields()
        let snapshotActive = existingSnapshot?.isBlockingEnabled ?? false

        if !authState.isAuthorized {
            if snapshotActive || hasActiveShields {
                return await clearAfterRevocation(
                    authorizationState: authState,
                    selectionSummary: selectionSummary,
                    selectionStorage: selectionStorage,
                    explicitError: nil
                )
            }
            return commit(
                FocusPoCState(
                    authorizationState: authState,
                    selectionSummary: selectionSummary,
                    isBlockingActive: false,
                    blockingStartedAt: nil,
                    selectionStorage: selectionStorage,
                    lastReconciliation: .none,
                    lastError: authorizationFailureForStart(authState)
                )
            )
        }

        if selectionSummary.isEmpty {
            if snapshotActive || hasActiveShields {
                return await clearBecauseSelectionEmpty(
                    authorizationState: authState,
                    selectionSummary: selectionSummary,
                    selectionStorage: selectionStorage,
                    explicitError: .emptyAppSelection
                )
            }
            return commit(
                FocusPoCState(
                    authorizationState: authState,
                    selectionSummary: selectionSummary,
                    isBlockingActive: false,
                    blockingStartedAt: nil,
                    selectionStorage: selectionStorage,
                    lastReconciliation: .none,
                    lastError: .emptyAppSelection
                )
            )
        }

        // Idempotent no-op if already persisted active and shields are currently enforced.
        if snapshotActive && hasActiveShields {
            return commit(
                FocusPoCState(
                    authorizationState: authState,
                    selectionSummary: selectionSummary,
                    isBlockingActive: true,
                    blockingStartedAt: existingSnapshot?.startedAt ?? currentState.blockingStartedAt,
                    selectionStorage: selectionStorage,
                    lastReconciliation: .none,
                    lastError: nil
                )
            )
        }

        // Persist enforcement intent BEFORE applying ManagedSettings shields.
        let now = clock.now
        let startedAt = (snapshotActive ? existingSnapshot?.startedAt : nil) ?? now
        let activeSnapshot = EnforcementSnapshot.active(
            startedAt: startedAt,
            updatedAt: now,
            selectionSummary: selectionSummary
        )

        do {
            _ = try await snapshotStore.saveSnapshot(activeSnapshot)
        } catch {
            return commit(
                FocusPoCState(
                    authorizationState: authState,
                    selectionSummary: selectionSummary,
                    isBlockingActive: hasActiveShields,
                    blockingStartedAt: hasActiveShields ? existingSnapshot?.startedAt : nil,
                    selectionStorage: selectionStorage,
                    lastReconciliation: .none,
                    lastError: mapPersistenceError(error)
                )
            )
        }

        do {
            try await shieldEnforcer.applyShields()
            return commit(
                FocusPoCState(
                    authorizationState: authState,
                    selectionSummary: selectionSummary,
                    isBlockingActive: true,
                    blockingStartedAt: startedAt,
                    selectionStorage: selectionStorage,
                    lastReconciliation: .none,
                    lastError: nil
                )
            )
        } catch {
            let baseError = mapEnforcementError(error)
            let rollbackSnapshot = EnforcementSnapshot.inactive(
                updatedAt: clock.now,
                selectionSummary: selectionSummary
            )
            let finalError: FocusError
            do {
                _ = try await snapshotStore.saveSnapshot(rollbackSnapshot)
                finalError = baseError
            } catch let rollbackError {
                finalError = appendRollbackFailure(baseError, rollbackError: rollbackError)
            }

            let stillActive = await shieldEnforcer.hasActiveShields()
            return commit(
                FocusPoCState(
                    authorizationState: authState,
                    selectionSummary: selectionSummary,
                    isBlockingActive: stillActive,
                    blockingStartedAt: nil,
                    selectionStorage: selectionStorage,
                    lastReconciliation: .none,
                    lastError: finalError
                )
            )
        }
    }

    /// Persists an inactive enforcement snapshot and clears active shields idempotently.
    public func stopBlocking() async -> FocusPoCState {
        let authState = await authorizer.currentAuthorizationState()

        var selectionSummary = currentState.selectionSummary
        var selectionStorage = currentState.selectionStorage
        var readError: FocusError?
        do {
            let loaded = try await selectionStore.loadSelectionSummary()
            selectionSummary = loaded.summary
            selectionStorage = loaded.storage
        } catch {
            readError = mapPersistenceError(error)
        }

        var saveError: FocusError?
        let inactiveSnapshot = EnforcementSnapshot.inactive(
            updatedAt: clock.now,
            selectionSummary: selectionSummary
        )
        do {
            _ = try await snapshotStore.saveSnapshot(inactiveSnapshot)
        } catch {
            saveError = mapPersistenceError(error)
        }

        var clearError: FocusError?
        do {
            try await shieldEnforcer.clearShields()
        } catch {
            clearError = mapEnforcementError(error)
        }

        let isBlockingActive: Bool
        if clearError == nil {
            isBlockingActive = false
        } else {
            isBlockingActive = await shieldEnforcer.hasActiveShields()
        }

        return commit(
            FocusPoCState(
                authorizationState: authState,
                selectionSummary: selectionSummary,
                isBlockingActive: isBlockingActive,
                blockingStartedAt: nil,
                selectionStorage: selectionStorage,
                lastReconciliation: .none,
                lastError: clearError ?? saveError ?? readError
            )
        )
    }

    /// Reacts to changes in the owner's local app selection.
    /// Clears shields if blocking is active and selection became empty; re-applies shields if blocking is active and non-empty.
    public func handleSelectionDidChange(_ newSummary: LocalSelectionSummary) async -> FocusPoCState {
        let authState = await authorizer.currentAuthorizationState()

        var selectionStorage = currentState.selectionStorage
        var readError: FocusError?
        do {
            let loaded = try await selectionStore.loadSelectionSummary()
            selectionStorage = loaded.storage
        } catch {
            readError = mapPersistenceError(error)
        }

        var existingSnapshot: EnforcementSnapshot?
        do {
            existingSnapshot = try await snapshotStore.loadSnapshot()
        } catch {
            readError = readError ?? mapPersistenceError(error)
        }

        let hasActiveShields = await shieldEnforcer.hasActiveShields()
        let snapshotActive = existingSnapshot?.isBlockingEnabled ?? false
        let wasActive = snapshotActive || hasActiveShields

        if !authState.isAuthorized {
            if wasActive {
                return await clearAfterRevocation(
                    authorizationState: authState,
                    selectionSummary: newSummary,
                    selectionStorage: selectionStorage,
                    explicitError: nil
                )
            }
            return commit(
                FocusPoCState(
                    authorizationState: authState,
                    selectionSummary: newSummary,
                    isBlockingActive: false,
                    blockingStartedAt: nil,
                    selectionStorage: selectionStorage,
                    lastReconciliation: .none,
                    lastError: readError
                )
            )
        }

        guard wasActive else {
            return commit(
                FocusPoCState(
                    authorizationState: authState,
                    selectionSummary: newSummary,
                    isBlockingActive: false,
                    blockingStartedAt: nil,
                    selectionStorage: selectionStorage,
                    lastReconciliation: .none,
                    lastError: readError
                )
            )
        }

        if newSummary.isEmpty {
            return await clearBecauseSelectionEmpty(
                authorizationState: authState,
                selectionSummary: newSummary,
                selectionStorage: selectionStorage,
                explicitError: readError
            )
        }

        // Persist updated active snapshot before re-applying shields for the new selection.
        let now = clock.now
        let startedAt = existingSnapshot?.startedAt ?? currentState.blockingStartedAt ?? now
        let updatedSnapshot = EnforcementSnapshot.active(
            startedAt: startedAt,
            updatedAt: now,
            selectionSummary: newSummary
        )

        do {
            _ = try await snapshotStore.saveSnapshot(updatedSnapshot)
        } catch {
            return commit(
                FocusPoCState(
                    authorizationState: authState,
                    selectionSummary: newSummary,
                    isBlockingActive: hasActiveShields,
                    blockingStartedAt: hasActiveShields ? startedAt : nil,
                    selectionStorage: selectionStorage,
                    lastReconciliation: .none,
                    lastError: mapPersistenceError(error)
                )
            )
        }

        do {
            try await shieldEnforcer.applyShields()
            return commit(
                FocusPoCState(
                    authorizationState: authState,
                    selectionSummary: newSummary,
                    isBlockingActive: true,
                    blockingStartedAt: startedAt,
                    selectionStorage: selectionStorage,
                    lastReconciliation: .reappliedShields,
                    lastError: readError
                )
            )
        } catch {
            let baseError = mapEnforcementError(error)
            let stillActive = await shieldEnforcer.hasActiveShields()
            var finalError = baseError
            if !stillActive {
                let rollbackSnapshot = EnforcementSnapshot.inactive(
                    updatedAt: clock.now,
                    selectionSummary: newSummary
                )
                do {
                    _ = try await snapshotStore.saveSnapshot(rollbackSnapshot)
                } catch let rollbackError {
                    finalError = appendRollbackFailure(baseError, rollbackError: rollbackError)
                }
            }
            return commit(
                FocusPoCState(
                    authorizationState: authState,
                    selectionSummary: newSummary,
                    isBlockingActive: stillActive,
                    blockingStartedAt: stillActive ? startedAt : nil,
                    selectionStorage: selectionStorage,
                    lastReconciliation: .none,
                    lastError: finalError
                )
            )
        }
    }

    /// Clears persisted app selection and updates active blocking accordingly.
    public func clearSelection() async -> FocusPoCState {
        do {
            try await selectionStore.clearSelection()
        } catch {
            let authState = await authorizer.currentAuthorizationState()
            let hasActiveShields = await shieldEnforcer.hasActiveShields()
            return commit(
                FocusPoCState(
                    authorizationState: authState,
                    selectionSummary: currentState.selectionSummary,
                    isBlockingActive: hasActiveShields,
                    blockingStartedAt: hasActiveShields ? currentState.blockingStartedAt : nil,
                    selectionStorage: currentState.selectionStorage,
                    lastReconciliation: .none,
                    lastError: mapPersistenceError(error)
                )
            )
        }
        return await handleSelectionDidChange(.empty(at: clock.now))
    }

    /// Reacts immediately to live authorization updates, clearing active shields on revocation.
    public func handleAuthorizationStatusChanged(_ newState: AuthorizationState) async -> FocusPoCState {
        return await reconcile(
            authorizationState: newState,
            explicitError: nil,
            reportIdleRevocation: true
        )
    }

    // MARK: - Private Reconciliation Helpers

    private func reconcile(
        authorizationState: AuthorizationState,
        explicitError: FocusError?,
        reportIdleRevocation: Bool
    ) async -> FocusPoCState {
        let wasAuthorizedBefore = currentState.authorizationState.isAuthorized

        var selectionSummary = currentState.selectionSummary
        var selectionStorage = currentState.selectionStorage
        var selectionLoaded = false
        var readError: FocusError?
        do {
            let loaded = try await selectionStore.loadSelectionSummary()
            selectionSummary = loaded.summary
            selectionStorage = loaded.storage
            selectionLoaded = true
        } catch {
            readError = mapPersistenceError(error)
        }

        var snapshot: EnforcementSnapshot?
        var snapshotLoaded = false
        do {
            snapshot = try await snapshotStore.loadSnapshot()
            snapshotLoaded = true
        } catch {
            readError = readError ?? mapPersistenceError(error)
        }

        let hasActiveShields = await shieldEnforcer.hasActiveShields()
        let snapshotActive = snapshot?.isBlockingEnabled ?? false

        // 1. Authorization not approved while snapshot or shields are active -> clear shields & deactivate snapshot.
        if !authorizationState.isAuthorized && (snapshotActive || hasActiveShields) {
            return await clearAfterRevocation(
                authorizationState: authorizationState,
                selectionSummary: selectionSummary,
                selectionStorage: selectionStorage,
                explicitError: explicitError ?? readError
            )
        }

        // 2. Approved and snapshot active, but persisted selection is empty -> clear shields & deactivate snapshot.
        if authorizationState.isAuthorized && snapshotActive && selectionLoaded && selectionSummary.isEmpty {
            return await clearBecauseSelectionEmpty(
                authorizationState: authorizationState,
                selectionSummary: selectionSummary,
                selectionStorage: selectionStorage,
                explicitError: explicitError ?? readError
            )
        }

        // 3. Approved, snapshot active, selection non-empty, but shields missing -> reapply shields.
        if authorizationState.isAuthorized && snapshotActive && selectionLoaded && !selectionSummary.isEmpty && !hasActiveShields {
            do {
                try await shieldEnforcer.applyShields()
                return commit(
                    FocusPoCState(
                        authorizationState: authorizationState,
                        selectionSummary: selectionSummary,
                        isBlockingActive: true,
                        blockingStartedAt: snapshot?.startedAt ?? clock.now,
                        selectionStorage: selectionStorage,
                        lastReconciliation: .reappliedShields,
                        lastError: explicitError ?? readError
                    )
                )
            } catch {
                let enforcementError = mapEnforcementError(error)
                let stillActive = await shieldEnforcer.hasActiveShields()
                return commit(
                    FocusPoCState(
                        authorizationState: authorizationState,
                        selectionSummary: selectionSummary,
                        isBlockingActive: stillActive,
                        blockingStartedAt: stillActive ? snapshot?.startedAt : nil,
                        selectionStorage: selectionStorage,
                        lastReconciliation: .none,
                        lastError: explicitError ?? enforcementError
                    )
                )
            }
        }

        // 4. Snapshot inactive (or nil) while shields are still active -> clear stale shields.
        if snapshotLoaded && !snapshotActive && hasActiveShields {
            do {
                try await shieldEnforcer.clearShields()
                return commit(
                    FocusPoCState(
                        authorizationState: authorizationState,
                        selectionSummary: selectionSummary,
                        isBlockingActive: false,
                        blockingStartedAt: nil,
                        selectionStorage: selectionStorage,
                        lastReconciliation: .clearedStaleShields,
                        lastError: explicitError ?? readError
                    )
                )
            } catch {
                let enforcementError = mapEnforcementError(error)
                let stillActive = await shieldEnforcer.hasActiveShields()
                return commit(
                    FocusPoCState(
                        authorizationState: authorizationState,
                        selectionSummary: selectionSummary,
                        isBlockingActive: stillActive,
                        blockingStartedAt: nil,
                        selectionStorage: selectionStorage,
                        lastReconciliation: .none,
                        lastError: explicitError ?? enforcementError
                    )
                )
            }
        }

        // 5. Consistent state (no reconciliation required).
        let isBlockingActive: Bool
        let blockingStartedAt: Date?
        if authorizationState.isAuthorized && snapshotActive && hasActiveShields {
            isBlockingActive = true
            blockingStartedAt = snapshot?.startedAt
        } else if !snapshotLoaded && hasActiveShields {
            isBlockingActive = true
            blockingStartedAt = currentState.blockingStartedAt
        } else {
            isBlockingActive = false
            blockingStartedAt = nil
        }

        let idleError: FocusError?
        if reportIdleRevocation {
            idleError = liveIdleAuthorizationError(
                newState: authorizationState,
                wasAuthorizedBefore: wasAuthorizedBefore
            )
        } else {
            idleError = nil
        }

        return commit(
            FocusPoCState(
                authorizationState: authorizationState,
                selectionSummary: selectionSummary,
                isBlockingActive: isBlockingActive,
                blockingStartedAt: blockingStartedAt,
                selectionStorage: selectionStorage,
                lastReconciliation: .none,
                lastError: explicitError ?? readError ?? idleError
            )
        )
    }

    private func clearAfterRevocation(
        authorizationState: AuthorizationState,
        selectionSummary: LocalSelectionSummary,
        selectionStorage: StorageLocation?,
        explicitError: FocusError?
    ) async -> FocusPoCState {
        var clearError: FocusError?
        do {
            try await shieldEnforcer.clearShields()
        } catch {
            clearError = mapEnforcementError(error)
        }

        var saveError: FocusError?
        let inactiveSnapshot = EnforcementSnapshot.inactive(
            updatedAt: clock.now,
            selectionSummary: selectionSummary
        )
        do {
            _ = try await snapshotStore.saveSnapshot(inactiveSnapshot)
        } catch {
            saveError = mapPersistenceError(error)
        }

        let isBlockingActive: Bool
        if clearError == nil {
            isBlockingActive = false
        } else {
            isBlockingActive = await shieldEnforcer.hasActiveShields()
        }

        let defaultRevocationError: FocusError
        switch authorizationState {
        case let .unavailable(reason):
            defaultRevocationError = .authorizationUnavailable(reason)
        case let .failed(message):
            defaultRevocationError = .authorizationFailed(message)
        case .denied, .notDetermined, .approved:
            defaultRevocationError = .authorizationRevoked
        }

        return commit(
            FocusPoCState(
                authorizationState: authorizationState,
                selectionSummary: selectionSummary,
                isBlockingActive: isBlockingActive,
                blockingStartedAt: nil,
                selectionStorage: selectionStorage,
                lastReconciliation: .clearedAfterAuthorizationRevocation,
                lastError: explicitError ?? clearError ?? saveError ?? defaultRevocationError
            )
        )
    }

    private func clearBecauseSelectionEmpty(
        authorizationState: AuthorizationState,
        selectionSummary: LocalSelectionSummary,
        selectionStorage: StorageLocation?,
        explicitError: FocusError?
    ) async -> FocusPoCState {
        var clearError: FocusError?
        do {
            try await shieldEnforcer.clearShields()
        } catch {
            clearError = mapEnforcementError(error)
        }

        var saveError: FocusError?
        let inactiveSnapshot = EnforcementSnapshot.inactive(
            updatedAt: clock.now,
            selectionSummary: selectionSummary
        )
        do {
            _ = try await snapshotStore.saveSnapshot(inactiveSnapshot)
        } catch {
            saveError = mapPersistenceError(error)
        }

        let isBlockingActive: Bool
        if clearError == nil {
            isBlockingActive = false
        } else {
            isBlockingActive = await shieldEnforcer.hasActiveShields()
        }

        return commit(
            FocusPoCState(
                authorizationState: authorizationState,
                selectionSummary: selectionSummary,
                isBlockingActive: isBlockingActive,
                blockingStartedAt: nil,
                selectionStorage: selectionStorage,
                lastReconciliation: .clearedBecauseSelectionEmpty,
                lastError: explicitError ?? clearError ?? saveError
            )
        )
    }

    private func commit(_ state: FocusPoCState) -> FocusPoCState {
        currentState = state
        return state
    }

    private func authorizationFailureForStart(_ state: AuthorizationState) -> FocusError {
        switch state {
        case .denied, .notDetermined:
            return .authorizationDenied
        case let .unavailable(reason):
            return .authorizationUnavailable(reason)
        case let .failed(message):
            return .authorizationFailed(message)
        case .approved:
            return .authorizationDenied
        }
    }

    private func liveIdleAuthorizationError(
        newState: AuthorizationState,
        wasAuthorizedBefore: Bool
    ) -> FocusError? {
        switch newState {
        case .approved:
            return nil
        case .denied, .notDetermined:
            return wasAuthorizedBefore ? .authorizationRevoked : nil
        case let .unavailable(reason):
            return .authorizationUnavailable(reason)
        case let .failed(message):
            return .authorizationFailed(message)
        }
    }

    private func resolveAuthorizationState(after error: FocusError) async -> AuthorizationState {
        switch error {
        case .authorizationDenied:
            return .denied
        case .authorizationRevoked:
            return .denied
        case let .authorizationUnavailable(reason):
            return .unavailable(reason: reason)
        case let .authorizationFailed(message):
            let current = await authorizer.currentAuthorizationState()
            switch current {
            case .denied, .unavailable, .failed:
                return current
            case .notDetermined, .approved:
                return .failed(message: message)
            }
        case .emptyAppSelection, .persistenceFailed, .enforcementFailed:
            return await authorizer.currentAuthorizationState()
        }
    }

    private func mapAuthorizationError(_ error: any Error) -> FocusError {
        if let focusError = error as? FocusError {
            return focusError
        }
        return .authorizationFailed(error.localizedDescription)
    }

    private func mapPersistenceError(_ error: any Error) -> FocusError {
        if let focusError = error as? FocusError {
            return focusError
        }
        return .persistenceFailed(error.localizedDescription)
    }

    private func mapEnforcementError(_ error: any Error) -> FocusError {
        if let focusError = error as? FocusError {
            return focusError
        }
        return .enforcementFailed(error.localizedDescription)
    }

    private func appendRollbackFailure(_ baseError: FocusError, rollbackError: any Error) -> FocusError {
        let rollbackMessage = rollbackError.localizedDescription
        if case let .enforcementFailed(message) = baseError {
            return .enforcementFailed("\(message) (rollback failed: \(rollbackMessage))")
        }
        return .enforcementFailed("\(baseError.localizedDescription) (rollback failed: \(rollbackMessage))")
    }
}

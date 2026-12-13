import Foundation

/// Coordinates local-first CloudKit synchronization without ever impacting Screen Time enforcement.
public actor CloudSyncCoordinator {
    private let localStore: any CloudSyncLocalStore
    private let transport: any CloudKitTransport
    private let stateStore: any CloudSyncStatePersisting
    private let clock: any FocusClock

    private var state = CloudSyncStateSnapshot()
    private var isSyncInProgress = false
    private var hasLoadedInitialState = false

    public init(
        localStore: any CloudSyncLocalStore,
        transport: any CloudKitTransport,
        stateStore: any CloudSyncStatePersisting,
        clock: any FocusClock = SystemFocusClock()
    ) {
        self.localStore = localStore
        self.transport = transport
        self.stateStore = stateStore
        self.clock = clock
    }

    public func currentState() async -> CloudSyncStateSnapshot {
        await loadStateIfNeeded()
        return state
    }

    /// Re-enables uploads after `.quotaExceeded` once the owner frees iCloud storage or taps Retry.
    public func resetQuotaPauseAndSync() async -> CloudSyncStateSnapshot {
        await loadStateIfNeeded()
        state.isQuotaPaused = false
        try? await stateStore.saveState(state)
        return await syncNow()
    }

    /// Executes pull -> deterministic merge -> dependency-ordered push. Never throws or disables local usage.
    @discardableResult
    public func syncNow() async -> CloudSyncStateSnapshot {
        await loadStateIfNeeded()
        guard !isSyncInProgress else { return state }
        isSyncInProgress = true
        defer { isSyncInProgress = false }

        let now = clock.now
        let accountState = await transport.checkAccountState()
        guard accountState == .available else {
            let pendingCount = (try? await countEligiblePendingRecords()) ?? state.pendingRecordNames.count
            state.status = .accountUnavailable(reason: accountState.displayReason)
            try? await stateStore.saveState(state)
            _ = pendingCount
            return state
        }

        // Force full re-fetch before uploading if offline longer than the tombstone retention window.
        if let lastSync = state.lastSuccessfulSyncAt {
            let staleThreshold = TimeInterval(CloudSyncConstants.tombstoneRetentionDays * 86_400)
            if now.timeIntervalSince(lastSync) > staleThreshold {
                state.lastChangeTokenData = nil
                state.needsFullResync = true
            }
        }

        state.status = .syncing
        try? await stateStore.saveState(state)

        do {
            try await ensureZoneIfNeeded()
            try await pullAndApplyChanges(allowZoneRecovery: true)

            if state.isQuotaPaused {
                state.status = .quotaExceeded
                try? await stateStore.saveState(state)
                return state
            }

            try await pushPendingRecords()

            let syncedAt = clock.now
            state.lastSuccessfulSyncAt = syncedAt
            state.needsFullResync = false
            state.pendingRecordNames.removeAll()
            state.status = .idle(lastSyncedAt: syncedAt)

            let compactionCutoff = syncedAt.addingTimeInterval(-TimeInterval(CloudSyncConstants.tombstoneRetentionDays * 86_400))
            try? await localStore.compactConfirmedTombstones(olderThan: compactionCutoff)

            try? await stateStore.saveState(state)
            return state
        } catch let transportError as CloudSyncTransportError {
            await handleTransportError(transportError)
            return state
        } catch {
            state.status = .failed(message: error.localizedDescription, lastSyncedAt: state.lastSuccessfulSyncAt)
            try? await stateStore.saveState(state)
            return state
        }
    }

    // MARK: - Steps

    private func ensureZoneIfNeeded() async throws {
        if !state.zoneCreated {
            try await transport.ensureZoneExists()
            state.zoneCreated = true
            try? await stateStore.saveState(state)
        }
    }

    private func pullAndApplyChanges(allowZoneRecovery: Bool) async throws {
        do {
            let pullResult = try await transport.fetchZoneChanges(since: state.lastChangeTokenData)
            if !pullResult.changedRecords.isEmpty || !pullResult.deletedRecordNames.isEmpty {
                try await localStore.applyRemoteChanges(
                    changed: pullResult.changedRecords,
                    deletedRecordNames: pullResult.deletedRecordNames
                )
            }
            if let token = pullResult.nextChangeTokenData {
                state.lastChangeTokenData = token
                try? await stateStore.saveState(state)
            }
        } catch CloudSyncTransportError.changeTokenExpired {
            state.lastChangeTokenData = nil
            state.needsFullResync = true
            let fullPull = try await transport.fetchZoneChanges(since: nil)
            if !fullPull.changedRecords.isEmpty || !fullPull.deletedRecordNames.isEmpty {
                try await localStore.applyRemoteChanges(
                    changed: fullPull.changedRecords,
                    deletedRecordNames: fullPull.deletedRecordNames
                )
            }
            state.lastChangeTokenData = fullPull.nextChangeTokenData
        } catch CloudSyncTransportError.zoneNotFound where allowZoneRecovery,
                CloudSyncTransportError.userDeletedZone where allowZoneRecovery {
            state.zoneCreated = false
            state.lastChangeTokenData = nil
            state.needsFullResync = true
            try await transport.ensureZoneExists()
            state.zoneCreated = true
            try await pullAndApplyChanges(allowZoneRecovery: false)
        }
    }

    private func pushPendingRecords() async throws {
        var remaining = try await loadUploadQueue()
        var conflictAttempts = 0

        while !remaining.isEmpty {
            let batch = Array(remaining.prefix(200))
            let result = try await transport.pushRecords(batch)

            if !result.savedRecords.isEmpty {
                try await localStore.markRecordsUploaded(result.savedRecords)
                let savedNames = Set(result.savedRecords.map(\.recordName))
                remaining.removeAll { savedNames.contains($0.recordName) }
                state.pendingRecordNames.subtract(savedNames)
            }

            if result.quotaExceeded {
                state.isQuotaPaused = true
                state.pendingRecordNames.formUnion(remaining.map(\.recordName))
                throw CloudSyncTransportError.quotaExceeded
            }

            if !result.conflicts.isEmpty {
                conflictAttempts += 1
                var resolvedLocal: [CloudSyncRecordPayload] = []
                for conflict in result.conflicts {
                    if let local = remaining.first(where: { $0.recordName == conflict.localRecordName }) {
                        let merged = CloudSyncMerger.merge(local: local, remote: conflict.serverRecord)
                        resolvedLocal.append(merged)
                    }
                }
                if !resolvedLocal.isEmpty {
                    try await localStore.applyRemoteChanges(changed: resolvedLocal, deletedRecordNames: [])
                }
                guard conflictAttempts < 3 else {
                    state.pendingRecordNames.formUnion(remaining.map(\.recordName))
                    if let transient = result.transientError {
                        throw transient
                    }
                    throw CloudSyncTransportError.unknown("Conflict resolution exceeded maximum retry rounds.")
                }
                // Replace conflicted items in remaining queue with merged versions (preserving remote systemFieldsArchive)
                let resolvedByName = Dictionary(uniqueKeysWithValues: resolvedLocal.map { ($0.recordName, $0) })
                remaining = CloudSyncMerger.sortForDependencyPush(
                    remaining.compactMap { item in
                        let candidate = resolvedByName[item.recordName] ?? item
                        return CloudSyncMerger.isEligibleForUpload(candidate) ? candidate : nil
                    }
                )
                continue
            }

            if let transient = result.transientError {
                state.pendingRecordNames.formUnion(remaining.map(\.recordName))
                throw transient
            }
        }
    }

    private func loadUploadQueue() async throws -> [CloudSyncRecordPayload] {
        let rawRecords = if state.needsFullResync {
            try await localStore.fetchAllSyncableRecords(includingDeleted: true)
        } else {
            try await localStore.fetchPendingUploadRecords()
        }
        return CloudSyncMerger.sortForDependencyPush(rawRecords.filter(CloudSyncMerger.isEligibleForUpload))
    }

    private func countEligiblePendingRecords() async throws -> Int {
        let records = try await localStore.fetchPendingUploadRecords()
        return records.filter(CloudSyncMerger.isEligibleForUpload).count
    }

    private func handleTransportError(_ error: CloudSyncTransportError) async {
        let pending = (try? await countEligiblePendingRecords()) ?? state.pendingRecordNames.count
        switch error {
        case .notAuthenticated:
            state.status = .accountUnavailable(reason: CloudSyncAccountState.noAccount.displayReason)
        case let .accountUnavailable(accountState):
            state.status = .accountUnavailable(reason: accountState.displayReason)
        case .quotaExceeded:
            state.isQuotaPaused = true
            state.status = .quotaExceeded
        case .networkUnavailable:
            state.status = .offline(pendingCount: pending)
        default:
            state.status = .failed(message: error.localizedDescription, lastSyncedAt: state.lastSuccessfulSyncAt)
        }
        try? await stateStore.saveState(state)
    }

    private func loadStateIfNeeded() async {
        guard !hasLoadedInitialState else { return }
        hasLoadedInitialState = true
        if let loaded = try? await stateStore.loadState() {
            state = loaded
        }
    }
}

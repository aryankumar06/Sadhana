import Foundation

/// SwiftData persistence adapter for pushing pending local records and applying merged remote CloudKit records.
public protocol CloudSyncLocalStore: Sendable {
    func fetchPendingUploadRecords() async throws -> [CloudSyncRecordPayload]
    func fetchAllSyncableRecords(includingDeleted: Bool) async throws -> [CloudSyncRecordPayload]
    func applyRemoteChanges(
        changed: [CloudSyncRecordPayload],
        deletedRecordNames: [String]
    ) async throws
    func markRecordsUploaded(
        _ savedRecords: [CloudSyncRecordPayload]
    ) async throws
    func compactConfirmedTombstones(olderThan cutoffDate: Date) async throws
}

/// Transport abstraction over Apple's private `CKDatabase` + custom `FocusPersonalZone`.
public protocol CloudKitTransport: Sendable {
    func checkAccountState() async -> CloudSyncAccountState
    func ensureZoneExists() async throws
    func fetchZoneChanges(since changeTokenData: Data?) async throws -> CloudSyncPullResult
    func pushRecords(_ records: [CloudSyncRecordPayload]) async throws -> CloudSyncBatchResult
}

/// Local-only persistence for sync change tokens, pending queue names, and quota/sync timestamps.
public protocol CloudSyncStatePersisting: Sendable {
    func loadState() async throws -> CloudSyncStateSnapshot
    func saveState(_ state: CloudSyncStateSnapshot) async throws
}

import FocusCore
import Foundation
import XCTest

final class CloudSyncMergerAndCoordinatorTests: XCTestCase {
    func testTombstoneWinsOverStaleEditAndNewerEditRevives() {
        let id = UUID()
        let t0 = Date(timeIntervalSince1970: 1_750_000_000)

        let tombstone = CloudSyncRecordPayload(
            id: id,
            entityType: .subject,
            createdAt: t0,
            updatedAt: t0.addingTimeInterval(20),
            isDeleted: true,
            deletedAt: t0.addingTimeInterval(20),
            originDeviceID: "device-a"
        )
        let olderEdit = CloudSyncRecordPayload(
            id: id,
            entityType: .subject,
            createdAt: t0,
            updatedAt: t0.addingTimeInterval(10),
            isDeleted: false,
            originDeviceID: "device-b",
            fields: ["name": .string("Algorithms")]
        )
        let mergedDelete = CloudSyncMerger.merge(local: olderEdit, remote: tombstone)
        XCTAssertTrue(mergedDelete.isDeleted)

        let newerEdit = CloudSyncRecordPayload(
            id: id,
            entityType: .subject,
            createdAt: t0,
            updatedAt: t0.addingTimeInterval(30),
            isDeleted: false,
            originDeviceID: "device-b",
            fields: ["name": .string("Algorithms")]
        )
        let mergedRevive = CloudSyncMerger.merge(local: tombstone, remote: newerEdit)
        XCTAssertFalse(mergedRevive.isDeleted)
        XCTAssertNil(mergedRevive.deletedAt)
        XCTAssertEqual(mergedRevive.fields["name"]?.stringValue, "Algorithms")
    }

    func testLectureProgressUnionsWatchedRangesAndPreservesLatestPosition() throws {
        let id = UUID()
        let t0 = Date(timeIntervalSince1970: 1_750_000_000)

        let rangesA = try LectureProgressCalculator.encodeRanges([WatchedRange(startSeconds: 0, endSeconds: 1800)!])
        let rangesB = try LectureProgressCalculator.encodeRanges([WatchedRange(startSeconds: 1200, endSeconds: 3600)!])

        let local = CloudSyncRecordPayload(
            id: id,
            entityType: .lectureProgress,
            createdAt: t0,
            updatedAt: t0.addingTimeInterval(10),
            originDeviceID: "iphone-1",
            fields: [
                "watchedRangesData": .bytes(rangesA),
                "lastPositionSeconds": .int64(1800),
                "lastWatchedAt": .date(t0.addingTimeInterval(10)),
                "isMarkedComplete": .bool(false),
            ]
        )
        let remote = CloudSyncRecordPayload(
            id: id,
            entityType: .lectureProgress,
            createdAt: t0,
            updatedAt: t0.addingTimeInterval(20),
            originDeviceID: "iphone-2",
            fields: [
                "watchedRangesData": .bytes(rangesB),
                "lastPositionSeconds": .int64(3600),
                "lastWatchedAt": .date(t0.addingTimeInterval(20)),
                "isMarkedComplete": .bool(true),
            ]
        )

        let merged = CloudSyncMerger.merge(local: local, remote: remote)
        XCTAssertEqual(merged.fields["watchedSeconds"]?.intValue, 3600)
        XCTAssertEqual(merged.fields["lastPositionSeconds"]?.intValue, 3600)
        XCTAssertEqual(merged.fields["isMarkedComplete"]?.boolValue, true)
    }

    func testDSAProblemTakesMaxAttemptsTimeAndNeverDowngradesSolved() {
        let id = UUID()
        let t0 = Date(timeIntervalSince1970: 1_750_000_000)

        let solved = CloudSyncRecordPayload(
            id: id,
            entityType: .dsaProblem,
            createdAt: t0,
            updatedAt: t0.addingTimeInterval(5),
            originDeviceID: "device-a",
            fields: [
                "statusRaw": .string("solved"),
                "attemptCount": .int64(3),
                "timeSpentSeconds": .int64(2400),
            ]
        )
        let newerUnstarted = CloudSyncRecordPayload(
            id: id,
            entityType: .dsaProblem,
            createdAt: t0,
            updatedAt: t0.addingTimeInterval(50),
            originDeviceID: "device-b",
            fields: [
                "statusRaw": .string("notStarted"),
                "attemptCount": .int64(0),
                "timeSpentSeconds": .int64(0),
            ]
        )

        let merged = CloudSyncMerger.merge(local: solved, remote: newerUnstarted)
        XCTAssertEqual(merged.fields["statusRaw"]?.stringValue, "solved")
        XCTAssertEqual(merged.fields["attemptCount"]?.intValue, 3)
        XCTAssertEqual(merged.fields["timeSpentSeconds"]?.intValue, 2400)
    }

    func testUploadEligibilityRejectsActiveSessionsTokensAndUnsupportedNewerSchemas() {
        let now = Date()
        let activeSession = CloudSyncRecordPayload(
            id: UUID(),
            entityType: .studySession,
            createdAt: now,
            updatedAt: now,
            originDeviceID: "dev",
            fields: ["stateRaw": .string("active")]
        )
        let completedSession = CloudSyncRecordPayload(
            id: UUID(),
            entityType: .studySession,
            createdAt: now,
            updatedAt: now,
            originDeviceID: "dev",
            fields: ["stateRaw": .string("completed")]
        )
        let illegalTokenPayload = CloudSyncRecordPayload(
            id: UUID(),
            entityType: .subject,
            createdAt: now,
            updatedAt: now,
            originDeviceID: "dev",
            fields: ["applicationTokens": .bytes(Data([0x01]))]
        )
        let futureSchemaRecord = CloudSyncRecordPayload(
            id: UUID(),
            entityType: .subject,
            schemaVersion: CloudSyncConstants.supportedSchemaVersion + 1,
            createdAt: now,
            updatedAt: now,
            originDeviceID: "dev"
        )

        XCTAssertFalse(CloudSyncMerger.isEligibleForUpload(activeSession))
        XCTAssertTrue(CloudSyncMerger.isEligibleForUpload(completedSession))
        XCTAssertFalse(CloudSyncMerger.isEligibleForUpload(illegalTokenPayload))
        XCTAssertFalse(CloudSyncMerger.isEligibleForUpload(futureSchemaRecord))
    }

    func testCoordinatorHandlesSignedOutQuotaExceededOfflineAndZoneRecovery() async {
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        let clock = SyncTestClock(now: now)
        let store = InMemoryCloudSyncLocalStore()
        let record = CloudSyncRecordPayload(
            id: UUID(),
            entityType: .subject,
            createdAt: now,
            updatedAt: now,
            originDeviceID: "dev-1",
            fields: ["name": .string("OS")]
        )
        await store.seedPending(record)

        let transport = MockCloudTransport()
        let stateStore = InMemorySyncStateStore()
        let coordinator = CloudSyncCoordinator(
            localStore: store,
            transport: transport,
            stateStore: stateStore,
            clock: clock
        )

        // 1. Signed out
        await transport.setAccountState(.noAccount)
        let signedOutState = await coordinator.syncNow()
        XCTAssertEqual(signedOutState.status, .accountUnavailable(reason: CloudSyncAccountState.noAccount.displayReason))

        // 2. Network offline
        await transport.setAccountState(.available)
        await transport.setNextFetchError(.networkUnavailable)
        let offlineState = await coordinator.syncNow()
        XCTAssertEqual(offlineState.status, .offline(pendingCount: 1))

        // 3. Quota exceeded pauses uploads without tight retry loops
        await transport.setNextFetchError(nil)
        await transport.setNextPushResult(CloudSyncBatchResult(quotaExceeded: true))
        let quotaState = await coordinator.syncNow()
        XCTAssertEqual(quotaState.status, .quotaExceeded)
        XCTAssertTrue(quotaState.isQuotaPaused)

        // Subsequent automatic sync stays paused on quota without re-pushing
        let pushesBefore = await transport.pushCallCount
        _ = await coordinator.syncNow()
        let pushesAfter = await transport.pushCallCount
        XCTAssertEqual(pushesAfter, pushesBefore)

        // 4. User resets quota pause -> uploads succeed cleanly
        await transport.setNextPushResult(CloudSyncBatchResult(savedRecords: [record]))
        let recoveredState = await coordinator.resetQuotaPauseAndSync()
        XCTAssertEqual(recoveredState.status, .idle(lastSyncedAt: now))
        XCTAssertFalse(recoveredState.isQuotaPaused)
        let uploadedCount = await store.uploadedCount
        XCTAssertEqual(uploadedCount, 1)
    }
}

private final class SyncTestClock: FocusClock, @unchecked Sendable {
    var now: Date
    init(now: Date) { self.now = now }
}

private actor InMemorySyncStateStore: CloudSyncStatePersisting {
    private var snapshot = CloudSyncStateSnapshot()
    func loadState() async throws -> CloudSyncStateSnapshot { snapshot }
    func saveState(_ state: CloudSyncStateSnapshot) async throws { snapshot = state }
}

private actor InMemoryCloudSyncLocalStore: CloudSyncLocalStore {
    private var records: [String: CloudSyncRecordPayload] = [:]
    private(set) var uploadedCount = 0

    func seedPending(_ record: CloudSyncRecordPayload) {
        records[record.recordName] = record
    }

    func fetchPendingUploadRecords() async throws -> [CloudSyncRecordPayload] {
        Array(records.values)
    }

    func fetchAllSyncableRecords(includingDeleted: Bool) async throws -> [CloudSyncRecordPayload] {
        Array(records.values).filter { includingDeleted || !$0.isDeleted }
    }

    func applyRemoteChanges(changed: [CloudSyncRecordPayload], deletedRecordNames: [String]) async throws {
        for r in changed { records[r.recordName] = r }
        for name in deletedRecordNames { records.removeValue(forKey: name) }
    }

    func markRecordsUploaded(_ savedRecords: [CloudSyncRecordPayload]) async throws {
        uploadedCount += savedRecords.count
        for r in savedRecords { records.removeValue(forKey: r.recordName) }
    }

    func compactConfirmedTombstones(olderThan cutoffDate: Date) async throws {}
}

private actor MockCloudTransport: CloudKitTransport {
    private var accountState: CloudSyncAccountState = .available
    private var nextFetchError: CloudSyncTransportError?
    private var nextPushResult = CloudSyncBatchResult()
    private(set) var pushCallCount = 0

    func setAccountState(_ state: CloudSyncAccountState) { accountState = state }
    func setNextFetchError(_ error: CloudSyncTransportError?) { nextFetchError = error }
    func setNextPushResult(_ result: CloudSyncBatchResult) { nextPushResult = result }

    func checkAccountState() async -> CloudSyncAccountState { accountState }
    func ensureZoneExists() async throws {}

    func fetchZoneChanges(since changeTokenData: Data?) async throws -> CloudSyncPullResult {
        if let nextFetchError { throw nextFetchError }
        return CloudSyncPullResult(nextChangeTokenData: Data([0x01]))
    }

    func pushRecords(_ records: [CloudSyncRecordPayload]) async throws -> CloudSyncBatchResult {
        pushCallCount += 1
        return nextPushResult
    }
}

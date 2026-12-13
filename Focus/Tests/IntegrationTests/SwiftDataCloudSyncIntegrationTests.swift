import FocusCore
import Foundation
import SwiftData
import XCTest
@testable import FocusiOS

final class SwiftDataCloudSyncIntegrationTests: XCTestCase {
    private var tempDirectory: URL!

    override func setUpWithError() throws {
        tempDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("FocusCloudSyncTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDirectory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempDirectory)
    }

    private struct DeviceStack {
        let workspace: SwiftDataStudyWorkspaceRepository
        let lecture: SwiftDataLectureRepository
        let dsa: SwiftDataDSARepository
        let session: SwiftDataSessionRepository
        let syncStore: SwiftDataCloudSyncStore
        let coordinator: CloudSyncCoordinator
    }

    private func makeDeviceStack(
        name: String,
        clock: any FocusClock,
        transport: FakeCloudKitServerTransport
    ) throws -> DeviceStack {
        let storeURL = tempDirectory.appendingPathComponent("\(name).sqlite")
        let container = try FocusModelContainerFactory.atURL(storeURL)
        let journal = FileCloudSyncStateStore(
            directoryURL: tempDirectory,
            fileName: "\(name)_sync_journal.json"
        )
        let originID = "device-\(name)"
        let syncStore = SwiftDataCloudSyncStore(
            modelContainer: container,
            journalStore: journal,
            originDeviceID: originID
        )
        let coordinator = CloudSyncCoordinator(
            localStore: syncStore,
            transport: transport,
            stateStore: journal,
            clock: clock
        )
        return DeviceStack(
            workspace: SwiftDataStudyWorkspaceRepository(modelContainer: container, clock: clock, originDeviceID: originID),
            lecture: SwiftDataLectureRepository(modelContainer: container, clock: clock, originDeviceID: originID),
            dsa: SwiftDataDSARepository(modelContainer: container, clock: clock, originDeviceID: originID),
            session: SwiftDataSessionRepository(modelContainer: container, clock: clock, originDeviceID: originID),
            syncStore: syncStore,
            coordinator: coordinator
        )
    }

    func testTwoDeviceConvergenceDarkModeLectureRangeUnionAndTerminalOnlySessions() async throws {
        let t0 = Date(timeIntervalSince1970: 1_750_000_000)
        let clockA = MutableSyncClock(now: t0)
        let clockB = MutableSyncClock(now: t0.addingTimeInterval(5))
        let server = FakeCloudKitServerTransport()

        let deviceA = try makeDeviceStack(name: "iphoneA", clock: clockA, transport: server)
        let deviceB = try makeDeviceStack(name: "iphoneB", clock: clockB, transport: server)

        // Device A enables Dark Mode, creates Subject + Lecture + 0..30m progress + completed session + active session
        var settingsA = try await deviceA.session.fetchSettings()
        settingsA.appearanceMode = .dark
        _ = try await deviceA.session.updateSettings(settingsA)

        let subject = try await deviceA.workspace.createSubject(CreateSubjectInput(name: "Operating Systems"))
        let lecture = try await deviceA.lecture.createLecture(
            CreateLectureInput(
                subjectID: subject.id,
                originalURL: "https://www.youtube.com/watch?v=dQw4w9WgXcQ",
                canonicalURL: "https://www.youtube.com/watch?v=dQw4w9WgXcQ",
                videoID: "dQw4w9WgXcQ",
                title: "OS 10h Course",
                durationSeconds: 36_000
            )
        )
        _ = try await deviceA.lecture.addWatchedRange(
            lectureID: lecture.id,
            range: WatchedRange(startSeconds: 0, endSeconds: 1800)!,
            updateLastPosition: true
        )

        let metaA = RecordMetadata(createdAt: t0, updatedAt: t0, originDeviceID: "device-iphoneA")
        let completedSession = StudySessionDTO(
            id: UUID(),
            title: "Completed Block",
            mode: .lecture,
            state: .completed,
            startedAt: t0,
            endedAt: t0.addingTimeInterval(5400),
            plannedBlockSeconds: 5400,
            plannedBreakSeconds: 900,
            plannedFocusSeconds: 5400,
            focusedSeconds: 5400,
            subjectID: subject.id,
            lectureID: lecture.id,
            metadata: metaA
        )
        let activeSession = StudySessionDTO(
            id: UUID(),
            title: "In-Flight Active Block",
            mode: .deepStudy,
            state: .active,
            startedAt: t0,
            plannedBlockSeconds: 1500,
            plannedBreakSeconds: 300,
            plannedFocusSeconds: 1500,
            currentIntervalStartedAt: t0,
            currentIntervalEndsAt: t0.addingTimeInterval(1500),
            metadata: metaA
        )
        _ = try await deviceA.session.saveSession(completedSession)
        _ = try await deviceA.session.saveSession(activeSession)

        // Sync A -> Server, then Server -> B
        let resultA = await deviceA.coordinator.syncNow()
        guard case .idle = resultA.status else {
            return XCTFail("Expected idle sync on A, got \(resultA.status)")
        }

        // Verify server NEVER received the active session or any Screen Time tokens
        let serverRecords = await server.allStoredRecords()
        let uploadedSessionIDs = serverRecords.filter { $0.entityType == .studySession }.map(\.id)
        XCTAssertEqual(uploadedSessionIDs, [completedSession.id])
        for rec in serverRecords {
            for key in rec.fields.keys {
                XCTAssertFalse(CloudSyncMerger.forbiddenFieldKeysLowercased.contains(key.lowercased()))
            }
        }

        _ = await deviceB.coordinator.syncNow()
        let settingsB = try await deviceB.session.fetchSettings()
        XCTAssertEqual(settingsB.appearanceMode, .dark)

        let subjectsB = try await deviceB.workspace.fetchSubjectSummaries(includeArchived: false)
        XCTAssertEqual(subjectsB.map(\.subject.id), [subject.id])

        let lecturesB = try await deviceB.lecture.fetchLectures(subjectID: subject.id)
        XCTAssertEqual(lecturesB.first?.watchedSeconds, 1800)

        let historyB = try await deviceB.session.fetchRecentSessions(limit: 10)
        XCTAssertEqual(historyB.map(\.id), [completedSession.id])

        // Concurrent edits on both devices -> lecture ranges union cleanly without data loss
        clockA.now = t0.addingTimeInterval(100)
        clockB.now = t0.addingTimeInterval(120)
        _ = try await deviceA.lecture.addWatchedRange(
            lectureID: lecture.id,
            range: WatchedRange(startSeconds: 1800, endSeconds: 3600)!,
            updateLastPosition: true
        )
        _ = try await deviceB.lecture.addWatchedRange(
            lectureID: lecture.id,
            range: WatchedRange(startSeconds: 2400, endSeconds: 4800)!,
            updateLastPosition: true
        )

        _ = await deviceA.coordinator.syncNow()
        _ = await deviceB.coordinator.syncNow()
        _ = await deviceA.coordinator.syncNow()

        let finalLectureA = try await deviceA.lecture.fetchLecture(id: lecture.id)
        let finalLectureB = try await deviceB.lecture.fetchLecture(id: lecture.id)
        XCTAssertEqual(finalLectureA?.watchedSeconds, 4800)
        XCTAssertEqual(finalLectureB?.watchedSeconds, 4800)
    }

    func testDuplicateDeliveryOrphanAttachmentOfflineAndQuotaPauseInSQLite() async throws {
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        let clock = MutableSyncClock(now: now)
        let server = FakeCloudKitServerTransport()
        let device = try makeDeviceStack(name: "single", clock: clock, transport: server)

        // 1. Seed orphan board + child column arriving out-of-order (column first, board second)
        let boardID = UUID()
        let colID = UUID()
        let orphanColumn = CloudSyncRecordPayload(
            id: colID,
            entityType: .boardColumn,
            createdAt: now,
            updatedAt: now,
            originDeviceID: "other",
            fields: [
                "title": .string("Planned"),
                "kindRaw": .string("planned"),
                "isDoneColumn": .bool(false),
                "sortOrder": .double(1),
                "boardID": .uuidString(boardID.uuidString),
            ]
        )
        let parentBoard = CloudSyncRecordPayload(
            id: boardID,
            entityType: .studyBoard,
            createdAt: now,
            updatedAt: now,
            originDeviceID: "other",
            fields: [
                "title": .string("Algorithms"),
                "defaultViewRaw": .string("kanban"),
                "sortOrder": .double(1),
                "isArchived": .bool(false),
            ]
        )

        // Deliver child before parent
        try await device.syncStore.applyRemoteChanges(changed: [orphanColumn], deletedRecordNames: [])
        let colsBeforeParent = try await device.workspace.fetchColumns(boardID: boardID)
        XCTAssertTrue(colsBeforeParent.isEmpty)

        // Now deliver parent + replay child twice (deduplication test)
        try await device.syncStore.applyRemoteChanges(changed: [parentBoard, orphanColumn], deletedRecordNames: [])
        let colsAfterParent = try await device.workspace.fetchColumns(boardID: boardID)
        XCTAssertEqual(colsAfterParent.map(\.id), [colID])

        // 2. Quota exceeded pauses upload while local SQLite writes continue unhindered
        await server.setForceQuotaExceeded(true)
        let localSubject = try await device.workspace.createSubject(CreateSubjectInput(name: "DBMS"))
        let quotaSnapshot = await device.coordinator.syncNow()
        XCTAssertEqual(quotaSnapshot.status, .quotaExceeded)
        XCTAssertTrue(quotaSnapshot.isQuotaPaused)

        let localSubjects = try await device.workspace.fetchSubjectSummaries(includeArchived: false)
        XCTAssertEqual(localSubjects.map(\.subject.id), [localSubject.id])

        // Recover after quota is freed
        await server.setForceQuotaExceeded(false)
        let recovered = await device.coordinator.resetQuotaPauseAndSync()
        guard case .idle = recovered.status else {
            return XCTFail("Expected idle after quota recovery, got \(recovered.status)")
        }
        let serverSubjects = await server.allStoredRecords().filter { $0.entityType == .subject }
        XCTAssertEqual(serverSubjects.map(\.id), [localSubject.id])
    }
}

private final class MutableSyncClock: FocusClock, @unchecked Sendable {
    var now: Date
    init(now: Date) { self.now = now }
}

/// Shared in-memory server simulating private CloudKit change tokens and server-wins conflict detection.
private actor FakeCloudKitServerTransport: CloudKitTransport {
    private struct StoredEntry {
        var payload: CloudSyncRecordPayload
        var revision: Int
    }

    private var entries: [String: StoredEntry] = [:]
    private var changeLog: [String] = []
    private var forceQuotaExceeded = false

    func setForceQuotaExceeded(_ value: Bool) {
        forceQuotaExceeded = value
    }

    func allStoredRecords() -> [CloudSyncRecordPayload] {
        entries.values.map(\.payload)
    }

    func checkAccountState() async -> CloudSyncAccountState {
        .available
    }

    func ensureZoneExists() async throws {}

    func fetchZoneChanges(since changeTokenData: Data?) async throws -> CloudSyncPullResult {
        let startIndex: Int
        if let changeTokenData,
           let str = String(data: changeTokenData, encoding: .utf8),
           let parsed = Int(str) {
            startIndex = max(0, min(parsed, changeLog.count))
        } else {
            startIndex = 0
        }

        let slicedNames = Set(changeLog[startIndex...])
        let changed = slicedNames.compactMap { entries[$0]?.payload }
        let nextToken = Data("\(changeLog.count)".utf8)

        return CloudSyncPullResult(
            changedRecords: changed,
            deletedRecordNames: [],
            nextChangeTokenData: nextToken
        )
    }

    func pushRecords(_ records: [CloudSyncRecordPayload]) async throws -> CloudSyncBatchResult {
        if forceQuotaExceeded {
            return CloudSyncBatchResult(quotaExceeded: true)
        }

        var saved: [CloudSyncRecordPayload] = []
        var conflicts: [CloudSyncConflictPair] = []

        for incoming in records {
            if let existing = entries[incoming.recordName] {
                let expectedRev = incoming.systemFieldsArchive.flatMap { Int(String(data: $0, encoding: .utf8) ?? "") }
                if expectedRev != existing.revision {
                    conflicts.append(CloudSyncConflictPair(localRecordName: incoming.recordName, serverRecord: existing.payload))
                    continue
                }
            }
            let nextRev = (entries[incoming.recordName]?.revision ?? 0) + 1
            var stored = incoming
            stored.systemFieldsArchive = Data("\(nextRev)".utf8)
            entries[incoming.recordName] = StoredEntry(payload: stored, revision: nextRev)
            changeLog.append(incoming.recordName)
            saved.append(stored)
        }

        return CloudSyncBatchResult(savedRecords: saved, conflicts: conflicts)
    }
}

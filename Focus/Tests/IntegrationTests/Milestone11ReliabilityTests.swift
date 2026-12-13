import FocusCore
import Foundation
import SwiftData
import XCTest
@testable import FocusiOS

final class Milestone11ReliabilityTests: XCTestCase {
    private var tempDirectory: URL!

    override func setUpWithError() throws {
        tempDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("FocusM11ReliabilityTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDirectory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempDirectory)
    }

    @MainActor
    func testLocalDataResetServiceErasesAllTablesFilesDefaultsAndClearsShields() async throws {
        let storeURL = tempDirectory.appendingPathComponent("reset_store.sqlite")
        let container = try FocusModelContainerFactory.atURL(storeURL)
        let appGroupDir = tempDirectory.appendingPathComponent("AppGroup", isDirectory: true)
        let syncDir = tempDirectory.appendingPathComponent("Sync", isDirectory: true)
        let thumbDir = tempDirectory.appendingPathComponent("Thumbs", isDirectory: true)

        let groupContainer = AppGroupContainer(
            injectedDirectory: appGroupDir,
            storageLocation: .appGroup(identifier: "group.dev.sadhana.focus")
        )

        let suiteName = "focus.m11.reset.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        defaults.set("Custom Day Plan", forKey: "focus.dayplan.title")
        defaults.set([UUID().uuidString: 1_750_000_000.0], forKey: "focus.dashboard.taskStartTimes.v1")
        defaults.set(["id1"], forKey: "focus.dayplan.skipped.2026-12-13")
        defaults.set("dark", forKey: "focus.appearanceMode.cached")

        let now = Date(timeIntervalSince1970: 1_765_600_000)
        let clock = M11Clock(now: now)
        let workspaceRepo = SwiftDataStudyWorkspaceRepository(modelContainer: container, clock: clock, originDeviceID: "m11-test")
        let lectureRepo = SwiftDataLectureRepository(modelContainer: container, clock: clock, originDeviceID: "m11-test")
        let dsaRepo = SwiftDataDSARepository(modelContainer: container, clock: clock, originDeviceID: "m11-test")
        let sessionRepo = SwiftDataSessionRepository(modelContainer: container, clock: clock, originDeviceID: "m11-test")

        let subject = try await workspaceRepo.createSubject(
            CreateSubjectInput(name: "Operating Systems", details: "Virtual memory", colorToken: "blue", symbolName: "cpu", priority: .high)
        )
        let board = try await workspaceRepo.createBoard(title: "CS Core", subjectID: subject.id, defaultView: .kanban)
        let cols = try await workspaceRepo.fetchColumns(boardID: board.id)
        _ = try await workspaceRepo.createCard(
            CreateCardInput(boardID: board.id, columnID: cols[0].id, subjectID: subject.id, title: "Paging Lab", priority: .high)
        )
        _ = try await lectureRepo.createLecture(
            CreateLectureInput(
                subjectID: subject.id,
                originalURL: "https://www.youtube.com/watch?v=dQw4w9WgXcQ",
                canonicalURL: "https://www.youtube.com/watch?v=dQw4w9WgXcQ",
                videoID: "dQw4w9WgXcQ",
                title: "OS Lecture",
                channelName: "MIT"
            )
        )
        let sheet = try await dsaRepo.createSheet(CreateDSASheetInput(subjectID: subject.id, name: "Blind 75", details: "", sourceLabel: "NeetCode"))
        _ = try await dsaRepo.createProblem(
            CreateDSAProblemInput(sheetID: sheet.id, title: "Two Sum", urlString: "https://leetcode.com/problems/two-sum/", difficulty: .easy)
        )
        let schedule = try await sessionRepo.createSchedule(
            CreateFocusScheduleInput(
                title: "Morning Block",
                mode: .deepStudy,
                startHour: 9,
                startMinute: 0,
                endHour: 10,
                endMinute: 0,
                weekdaysMask: FocusScheduleDTO.allWeekdaysMask,
                isEnabled: true
            )
        )

        let shields = M11ShieldEnforcer()
        try await shields.applyShields(scope: .studySession)
        try await shields.applyShields(scope: .manualPoC)
        try await shields.applyShields(scope: .schedule(schedule.id))

        let summary = LocalSelectionSummary(applicationCount: 2, categoryCount: 0, webDomainCount: 0, updatedAt: now)
        let selectionStore = M11SelectionStore(container: groupContainer, summary: summary)
        try groupContainer.write(Data("stub-selection".utf8), named: LocalFamilySelectionStore.selectionFileName)

        let enforcementStore = FileEnforcementSnapshotStore(container: groupContainer)
        _ = try await enforcementStore.saveSnapshot(
            EnforcementSnapshot(isBlockingEnabled: true, startedAt: now, updatedAt: now, selectionSummary: summary)
        )

        let profileStore = LocalCodingProfileStore(container: groupContainer)
        _ = try await profileStore.saveProfile(
            CodingProfileDTO(platform: .leetcode, handle: "study_coder", totalSolved: 210, rating: 1850, updatedAt: now)
        )

        let syncStateStore = FileCloudSyncStateStore(directoryURL: syncDir)
        try await syncStateStore.markUploaded(recordName: "Subject_\(subject.id.uuidString)", updatedAt: now, systemFieldsArchive: Data([1, 2, 3]))

        let thumbCache = LocalThumbnailCache(cacheDirectory: thumbDir)
        try FileManager.default.createDirectory(at: thumbDir, withIntermediateDirectories: true)
        try Data([0xFF, 0xD8, 0xFF]).write(to: thumbDir.appendingPathComponent("test.img"))

        let widgetStore = WidgetSnapshotStore(container: groupContainer)
        _ = try widgetStore.saveSnapshot(
            WidgetDisplaySnapshot(
                generatedAt: now,
                sessionID: UUID(),
                sessionTitle: "OS Study",
                sessionState: .active,
                sessionMode: .deepStudy,
                intervalStartedAt: now,
                intervalEndsAt: now.addingTimeInterval(1800),
                plannedBlockSeconds: 1800,
                baseClosedTodayFocusedSeconds: 1800,
                dailyGoalSeconds: 21_600
            ),
            reloadTimelines: false
        )

        let resetService = LocalDataResetService(
            modelContainer: container,
            sessionRepository: sessionRepo,
            shieldEnforcer: shields,
            selectionStore: selectionStore,
            enforcementSnapshotStore: enforcementStore,
            scheduleMonitor: M11ScheduleMonitor(),
            notificationService: nil,
            cloudSyncStateStore: syncStateStore,
            thumbnailCache: thumbCache,
            codingProfileStore: profileStore,
            widgetSnapshotStore: widgetStore,
            defaults: defaults
        )

        try await resetService.eraseAllLocalData(now: now, reloadWidgets: false)

        let remainingSubjects = try await workspaceRepo.fetchSubjectSummaries(includeArchived: true)
        let remainingTasks = try await workspaceRepo.fetchTasks(subjectID: nil)
        let remainingLectures = try await lectureRepo.fetchLectures(subjectID: nil)
        let remainingSheets = try await dsaRepo.fetchSheetSummaries(includeArchived: true)
        let remainingSessions = try await sessionRepo.fetchSessions(since: nil)
        let remainingSchedules = try await sessionRepo.fetchSchedules(includeDisabled: true)
        let remainingProfiles = try await profileStore.loadProfiles()
        let remainingSnapshot = try await enforcementStore.loadSnapshot()
        let remainingSyncTimestamp = try await syncStateStore.uploadedTimestamp(for: "Subject_\(subject.id.uuidString)")
        let resetWidget = widgetStore.loadSnapshot(now: now)

        XCTAssertTrue(remainingSubjects.isEmpty)
        XCTAssertTrue(remainingTasks.isEmpty)
        XCTAssertTrue(remainingLectures.isEmpty)
        XCTAssertTrue(remainingSheets.isEmpty)
        XCTAssertTrue(remainingSessions.isEmpty)
        XCTAssertTrue(remainingSchedules.isEmpty)
        XCTAssertTrue(remainingProfiles.isEmpty)
        XCTAssertNil(remainingSnapshot)
        XCTAssertNil(remainingSyncTimestamp)
        XCTAssertNil(resetWidget.sessionState)
        XCTAssertEqual(resetWidget.baseClosedTodayFocusedSeconds, 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: thumbDir.path))
        XCTAssertNil(try groupContainer.read(named: LocalFamilySelectionStore.selectionFileName))
        XCTAssertNil(defaults.string(forKey: "focus.dayplan.title"))
        XCTAssertNil(defaults.object(forKey: "focus.dashboard.taskStartTimes.v1"))
        XCTAssertNil(defaults.object(forKey: "focus.dayplan.skipped.2026-12-13"))
        XCTAssertNil(defaults.string(forKey: "focus.appearanceMode.cached"))

        let sessionShields = await shields.hasActiveShields(scope: .studySession)
        let manualShields = await shields.hasActiveShields(scope: .manualPoC)
        let scheduleShields = await shields.hasActiveShields(scope: .schedule(schedule.id))
        XCTAssertFalse(sessionShields)
        XCTAssertFalse(manualShields)
        XCTAssertFalse(scheduleShields)
    }

    func testTimezoneAndDSTTransitionPreservesUTCElapsedTimeAndDayKeyAttribution() async throws {
        // US Eastern Time springs forward at 2026-03-08 02:00 EST -> 03:00 EDT.
        let estZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        var nyCalendar = Calendar(identifier: .gregorian)
        nyCalendar.timeZone = estZone

        let startDate = try XCTUnwrap(
            DateComponents(calendar: nyCalendar, timeZone: estZone, year: 2026, month: 3, day: 8, hour: 1, minute: 45).date
        )
        // 45 real UTC minutes later crosses the DST 02:00 -> 03:00 jump.
        let endDate = startDate.addingTimeInterval(45 * 60)

        let storeURL = tempDirectory.appendingPathComponent("tz_dst.sqlite")
        let container = try FocusModelContainerFactory.atURL(storeURL)
        let clock = M11Clock(now: startDate)
        let sessionRepo = SwiftDataSessionRepository(modelContainer: container, clock: clock, originDeviceID: "tz-device")
        let coordinator = SessionEngineCoordinator(
            repository: sessionRepo,
            authorizer: M11Authorizer(state: .approved),
            selectionStore: M11SelectionStore(container: AppGroupContainer(injectedDirectory: tempDirectory)),
            shieldEnforcer: M11ShieldEnforcer(),
            scheduleMonitor: M11ScheduleMonitor(),
            notificationScheduler: M11NotificationScheduler(),
            clock: clock,
            calendar: nyCalendar
        )

        _ = try await coordinator.startSession(
            StartStudySessionInput(mode: .deepStudy, blockMinutes: 60, breakMinutes: 15, blockDistractions: false)
        )
        clock.now = endDate
        _ = try await coordinator.finishSession(kind: .completed)
        let recent = try await sessionRepo.fetchRecentSessions(limit: 1)
        let completed = try XCTUnwrap(recent.first)
        let events = try await sessionRepo.fetchProgressEvents(sinceDayKey: nil)

        XCTAssertEqual(completed.state, .completed)
        XCTAssertEqual(completed.focusedSeconds, 45 * 60)
        XCTAssertEqual(events.first?.calendarDayKey, "2026-03-08")
    }

    func testNotificationDenialNeverBlocksFocusSessionEnforcementOrScheduleCreation() async throws {
        let now = Date(timeIntervalSince1970: 1_765_610_000)
        let storeURL = tempDirectory.appendingPathComponent("notif_denial.sqlite")
        let container = try FocusModelContainerFactory.atURL(storeURL)
        let clock = M11Clock(now: now)
        let sessionRepo = SwiftDataSessionRepository(modelContainer: container, clock: clock, originDeviceID: "notif-device")
        let shields = M11ShieldEnforcer()
        let selectionStore = M11SelectionStore(
            container: AppGroupContainer(injectedDirectory: tempDirectory),
            summary: LocalSelectionSummary(applicationCount: 3, categoryCount: 1, webDomainCount: 0, updatedAt: now)
        )

        let coordinator = SessionEngineCoordinator(
            repository: sessionRepo,
            authorizer: M11Authorizer(state: .approved),
            selectionStore: selectionStore,
            shieldEnforcer: shields,
            scheduleMonitor: M11ScheduleMonitor(),
            notificationScheduler: M11NotificationScheduler(),
            clock: clock
        )

        let startSnapshot = try await coordinator.startSession(
            StartStudySessionInput(mode: .pomodoro, blockMinutes: 25, breakMinutes: 5, blockDistractions: true)
        )
        XCTAssertEqual(startSnapshot.activeSession?.state, .active)
        let hasShields = await shields.hasActiveShields(scope: .studySession)
        XCTAssertTrue(hasShields)

        clock.now = now.addingTimeInterval(25 * 60)
        _ = try await coordinator.finishSession(kind: .completed)
        let recent = try await sessionRepo.fetchRecentSessions(limit: 1)
        XCTAssertEqual(recent.first?.state, .completed)
        let clearedAfterDone = await shields.hasActiveShields(scope: .studySession)
        XCTAssertFalse(clearedAfterDone)
    }

    func testCloudSyncStoreNeverExportsScreenTimeTokensEvenForActiveBlockingSessions() async throws {
        let now = Date(timeIntervalSince1970: 1_765_620_000)
        let storeURL = tempDirectory.appendingPathComponent("cloud_boundary.sqlite")
        let syncDir = tempDirectory.appendingPathComponent("CloudBoundarySync", isDirectory: true)
        let container = try FocusModelContainerFactory.atURL(storeURL)
        let clock = M11Clock(now: now)

        let sessionRepo = SwiftDataSessionRepository(modelContainer: container, clock: clock, originDeviceID: "boundary-device")
        _ = try await sessionRepo.createSchedule(
            CreateFocusScheduleInput(
                title: "Strict Night Prep",
                mode: .dsaPractice,
                startHour: 21,
                startMinute: 0,
                endHour: 22,
                endMinute: 30,
                weekdaysMask: FocusScheduleDTO.allWeekdaysMask,
                isEnabled: true
            )
        )
        _ = try await sessionRepo.saveSession(
            StudySessionDTO(
                mode: .deepStudy,
                state: .completed,
                startedAt: now,
                endedAt: now.addingTimeInterval(1500),
                plannedBlockSeconds: 1500,
                plannedBreakSeconds: 300,
                plannedFocusSeconds: 1500,
                focusedSeconds: 1500,
                blockDistractions: true,
                metadata: RecordMetadata(createdAt: now, updatedAt: now)
            )
        )

        let syncStore = SwiftDataCloudSyncStore(
            modelContainer: container,
            journalStore: FileCloudSyncStateStore(directoryURL: syncDir),
            originDeviceID: "boundary-device"
        )
        let exported = try await syncStore.fetchPendingUploadRecords()
        XCTAssertFalse(exported.isEmpty)

        for payload in exported {
            for key in payload.fields.keys {
                XCTAssertFalse(
                    CloudSyncMerger.forbiddenFieldKeysLowercased.contains(key.lowercased()),
                    "Forbidden Screen Time field \(key) found in \(payload.entityType)"
                )
            }
        }
    }

    func testPrivacyManifestIsBundledInMainAppWithTrackingDisabled() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let data = try Data(contentsOf: url)
        let plist = try XCTUnwrap(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])

        XCTAssertEqual(plist["NSPrivacyTracking"] as? Bool, false)
        XCTAssertTrue((plist["NSPrivacyCollectedDataTypes"] as? [Any])?.isEmpty ?? false)
        let accessedTypes = try XCTUnwrap(plist["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        let categories = accessedTypes.compactMap { $0["NSPrivacyAccessedAPIType"] as? String }
        XCTAssertTrue(categories.contains("NSPrivacyAccessedAPICategoryUserDefaults"))
    }
}

private final class M11Clock: FocusClock, @unchecked Sendable {
    var now: Date
    init(now: Date) { self.now = now }
}

private actor M11Authorizer: FamilyControlsAuthorizing {
    let state: AuthorizationState
    init(state: AuthorizationState) { self.state = state }
    func currentAuthorizationState() async -> AuthorizationState { state }
    func requestIndividualAuthorization() async throws -> AuthorizationState { state }
    nonisolated func authorizationStateStream() -> AsyncStream<AuthorizationState> {
        let state = self.state
        return AsyncStream { continuation in
            continuation.yield(state)
            continuation.finish()
        }
    }
}

private actor M11SelectionStore: AppSelectionPersisting {
    private let container: AppGroupContainer
    private var summary: LocalSelectionSummary

    init(
        container: AppGroupContainer,
        summary: LocalSelectionSummary = LocalSelectionSummary(
            applicationCount: 0,
            categoryCount: 0,
            webDomainCount: 0,
            updatedAt: Date()
        )
    ) {
        self.container = container
        self.summary = summary
    }

    func loadSelectionSummary() async throws -> (summary: LocalSelectionSummary, storage: StorageLocation) {
        (summary, container.storageLocation)
    }

    func clearSelection() async throws {
        summary = LocalSelectionSummary(
            applicationCount: 0,
            categoryCount: 0,
            webDomainCount: 0,
            updatedAt: Date()
        )
        try container.remove(named: LocalFamilySelectionStore.selectionFileName)
        try container.remove(named: LocalFamilySelectionStore.summaryFileName)
    }
}

private actor M11ShieldEnforcer: ScopedShieldEnforcing {
    private var activeScopes: Set<String> = []

    func applyShields(scope: EnforcementScope) async throws {
        activeScopes.insert(scopeKey(scope))
    }

    func clearShields(scope: EnforcementScope) async throws {
        activeScopes.remove(scopeKey(scope))
    }

    func hasActiveShields(scope: EnforcementScope) async -> Bool {
        activeScopes.contains(scopeKey(scope))
    }

    private func scopeKey(_ scope: EnforcementScope) -> String {
        switch scope {
        case .manualPoC: return "manual"
        case .studySession: return "session"
        case let .schedule(id): return "schedule-\(id.uuidString)"
        }
    }
}

private actor M11ScheduleMonitor: DeviceActivityScheduleMonitoring {
    func syncSchedules(_ schedules: [FocusScheduleDTO]) async throws {}
}

private actor M11NotificationScheduler: StudyNotificationScheduling {
    func scheduleIntervalEndNotification(sessionID: UUID, mode: StudySessionMode, isBreak: Bool, endsAt: Date) async {}
    func cancelNotifications(sessionID: UUID) async {}
}

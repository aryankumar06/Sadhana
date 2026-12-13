import FocusCore
import Foundation
import SwiftData
import XCTest
@testable import FocusiOS

final class SwiftDataSessionPersistenceTests: XCTestCase {
    private var tempDirectory: URL!
    private var storeURL: URL!

    override func setUpWithError() throws {
        tempDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("FocusSessionPersistenceTests-\(UUID().uuidString)", isDirectory: true)
        storeURL = tempDirectory.appendingPathComponent("StudyWorkspace.sqlite")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempDirectory)
    }

    private func makeCoordinator(
        clock: any FocusClock,
        shields: IntegrationScopedShieldEnforcer,
        calendar: Calendar = .current
    ) throws -> (SwiftDataSessionRepository, SessionEngineCoordinator) {
        let container = try FocusModelContainerFactory.atURL(storeURL)
        let repo = SwiftDataSessionRepository(
            modelContainer: container,
            clock: clock,
            originDeviceID: "session-integration-device"
        )
        let coordinator = SessionEngineCoordinator(
            repository: repo,
            authorizer: IntegrationAuthorizer(),
            selectionStore: IntegrationSelectionStore(),
            shieldEnforcer: shields,
            scheduleMonitor: IntegrationScheduleMonitor(),
            notificationScheduler: IntegrationNotificationScheduler(),
            clock: clock,
            calendar: calendar
        )
        return (repo, coordinator)
    }

    func testForceQuitRelaunchReconcilesExpiredBlockAtPlannedEndWithoutFabricatingHours() async throws {
        let start = Date(timeIntervalSince1970: 1_750_000_000)
        let shields = IntegrationScopedShieldEnforcer()

        do {
            let (_, coordinator1) = try makeCoordinator(clock: MutableIntegrationClock(now: start), shields: shields)
            let snapshot = try await coordinator1.startSession(
                StartStudySessionInput(
                    title: "OS Concurrency",
                    mode: .deepStudy,
                    blockMinutes: 25,
                    breakMinutes: 5,
                    blockDistractions: true
                )
            )
            XCTAssertEqual(snapshot.activeSession?.state, .active)
            let shieldedDuringRun = await shields.hasActiveShields(scope: .studySession)
            XCTAssertTrue(shieldedDuringRun)
        }

        // Simulate app termination and relaunch 5 hours later against the same SQLite database.
        let relaunchTime = start.addingTimeInterval(5 * 3600)
        let (repo2, coordinator2) = try makeCoordinator(clock: MutableIntegrationClock(now: relaunchTime), shields: shields)
        let reconciled = try await coordinator2.reconcileOnLaunch()
        XCTAssertNil(reconciled.activeSession)
        XCTAssertFalse(reconciled.hasSessionShields)

        let recent = try await repo2.fetchRecentSessions(limit: 5)
        let session = try XCTUnwrap(recent.first)
        XCTAssertEqual(session.state, .completed)
        XCTAssertEqual(session.focusedSeconds, 25 * 60)
        XCTAssertEqual(session.endedAt, start.addingTimeInterval(25 * 60))

        let dayKey = StudySessionStateMachine.calendarDayKey(for: start)
        let dayFocused = try await repo2.fetchTotalFocusedSeconds(calendarDayKey: dayKey)
        XCTAssertEqual(dayFocused, 25 * 60)
    }

    func testOverlappingScheduleShieldSurvivesSessionBreakAndCompletionInSQLite() async throws {
        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let start = try XCTUnwrap(DateComponents(calendar: utcCal, year: 2026, month: 5, day: 11, hour: 10, minute: 0).date)
        let clock = MutableIntegrationClock(now: start)
        let shields = IntegrationScopedShieldEnforcer()

        let (_, coordinator) = try makeCoordinator(clock: clock, shields: shields, calendar: utcCal)
        let schedule = try await coordinator.createSchedule(
            CreateFocusScheduleInput(
                title: "Deep Work Block",
                mode: .deepStudy,
                startHour: 9,
                startMinute: 0,
                endHour: 12,
                endMinute: 0,
                weekdaysMask: FocusScheduleDTO.allWeekdaysMask
            )
        )

        _ = try await coordinator.startSession(
            StartStudySessionInput(
                mode: .lecture,
                blockMinutes: 90,
                breakMinutes: 15,
                blockDistractions: true,
                breakShieldPolicy: .liftSessionShields
            )
        )

        clock.now = start.addingTimeInterval(40 * 60)
        _ = try await coordinator.startBreak()
        let sessionShieldOnBreak = await shields.hasActiveShields(scope: .studySession)
        let scheduleShieldOnBreak = await shields.hasActiveShields(scope: .schedule(schedule.id))
        XCTAssertFalse(sessionShieldOnBreak)
        XCTAssertTrue(scheduleShieldOnBreak)

        clock.now = start.addingTimeInterval(55 * 60)
        _ = try await coordinator.finishSession(kind: .completed)
        let sessionShieldAfterComplete = await shields.hasActiveShields(scope: .studySession)
        let scheduleShieldAfterComplete = await shields.hasActiveShields(scope: .schedule(schedule.id))
        XCTAssertFalse(sessionShieldAfterComplete)
        XCTAssertTrue(scheduleShieldAfterComplete)
    }

    func testFocusSettingsSingletonAndProgressEventIdempotencyPersistAcrossContainers() async throws {
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        let shields = IntegrationScopedShieldEnforcer()

        do {
            let (repo1, _) = try makeCoordinator(clock: MutableIntegrationClock(now: now), shields: shields)
            var settings = try await repo1.fetchSettings()
            XCTAssertEqual(settings.id, FocusSettingsDTO.singletonID)
            settings.dailyFocusGoalSeconds = 8 * 3600
            settings.defaultBreakMinutes = 20
            settings.strictMode = true
            _ = try await repo1.updateSettings(settings)

            let eventID = UUID()
            let meta = RecordMetadata(createdAt: now, updatedAt: now)
            let focusEvent = ProgressEventDTO(
                id: eventID,
                kind: .focusBlockCompleted,
                occurredAt: now,
                calendarDayKey: "2026-05-11",
                durationSeconds: 3600,
                mode: .deepStudy,
                metadata: meta
            )
            let breakEvent = ProgressEventDTO(
                id: UUID(),
                kind: .breakBlockCompleted,
                occurredAt: now,
                calendarDayKey: "2026-05-11",
                durationSeconds: 900,
                mode: .deepStudy,
                metadata: meta
            )
            // Record the same deterministic focus event twice -> idempotent deduplication
            _ = try await repo1.recordProgressEvent(focusEvent)
            _ = try await repo1.recordProgressEvent(focusEvent)
            _ = try await repo1.recordProgressEvent(breakEvent)
        }

        let (repo2, _) = try makeCoordinator(clock: MutableIntegrationClock(now: now), shields: shields)
        let persistedSettings = try await repo2.fetchSettings()
        XCTAssertEqual(persistedSettings.id, FocusSettingsDTO.singletonID)
        XCTAssertEqual(persistedSettings.dailyFocusGoalSeconds, 8 * 3600)
        XCTAssertEqual(persistedSettings.defaultBreakMinutes, 20)
        XCTAssertTrue(persistedSettings.strictMode)

        let totalFocus = try await repo2.fetchTotalFocusedSeconds(calendarDayKey: "2026-05-11")
        let totalBreak = try await repo2.fetchTotalBreakSeconds(calendarDayKey: "2026-05-11")
        XCTAssertEqual(totalFocus, 3600)
        XCTAssertEqual(totalBreak, 900)
    }
}

// MARK: - Integration Test Doubles

private final class MutableIntegrationClock: FocusClock, @unchecked Sendable {
    var now: Date
    init(now: Date) { self.now = now }
}

private actor IntegrationAuthorizer: FamilyControlsAuthorizing {
    func currentAuthorizationState() async -> AuthorizationState { .approved }
    func requestIndividualAuthorization() async throws -> AuthorizationState { .approved }
    nonisolated func authorizationStateStream() -> AsyncStream<AuthorizationState> {
        AsyncStream { $0.finish() }
    }
}

private actor IntegrationSelectionStore: AppSelectionPersisting {
    func loadSelectionSummary() async throws -> (summary: LocalSelectionSummary, storage: StorageLocation) {
        (LocalSelectionSummary(applicationCount: 2, categoryCount: 1, webDomainCount: 0, updatedAt: Date()), .appGroup(identifier: "group.dev.sadhana.focus"))
    }
    func clearSelection() async throws {}
}

private actor IntegrationScopedShieldEnforcer: ScopedShieldEnforcing {
    private var scopes: Set<EnforcementScope> = []
    func applyShields(scope: EnforcementScope) async throws { scopes.insert(scope) }
    func clearShields(scope: EnforcementScope) async throws { scopes.remove(scope) }
    func hasActiveShields(scope: EnforcementScope) async -> Bool { scopes.contains(scope) }
}

private actor IntegrationScheduleMonitor: DeviceActivityScheduleMonitoring {
    func syncSchedules(_ schedules: [FocusScheduleDTO]) async throws {}
}

private actor IntegrationNotificationScheduler: StudyNotificationScheduling {
    func scheduleIntervalEndNotification(sessionID: UUID, mode: StudySessionMode, isBreak: Bool, endsAt: Date) async {}
    func cancelNotifications(sessionID: UUID) async {}
}

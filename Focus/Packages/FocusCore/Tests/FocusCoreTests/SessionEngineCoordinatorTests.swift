import FocusCore
import Foundation
import XCTest

final class SessionEngineCoordinatorTests: XCTestCase {
    func testPersistBeforeEnforceRollbackWhenShieldFails() async throws {
        let start = Date(timeIntervalSince1970: 1_750_000_000)
        let clock = MutableTestClock(now: start)
        let repo = InMemoryStudySessionRepository()
        let auth = MockAuthorizer(state: .approved)
        let selection = MockSelectionStore(summary: LocalSelectionSummary(applicationCount: 2, categoryCount: 0, webDomainCount: 0, updatedAt: start))
        let shields = MockScopedShieldEnforcer(failScopes: [.studySession])
        let monitor = MockScheduleMonitor()
        let notifications = MockNotificationScheduler()

        let coordinator = SessionEngineCoordinator(
            repository: repo,
            authorizer: auth,
            selectionStore: selection,
            shieldEnforcer: shields,
            scheduleMonitor: monitor,
            notificationScheduler: notifications,
            clock: clock
        )

        do {
            _ = try await coordinator.startSession(
                StartStudySessionInput(mode: .deepStudy, blockMinutes: 90, breakMinutes: 15, blockDistractions: true)
            )
            XCTFail("Expected enforcement failure")
        } catch let error as StudySessionError {
            guard case .enforcementFailed = error else {
                XCTFail("Unexpected error \(error)")
                return
            }
        }

        let active = try await repo.fetchActiveSession()
        XCTAssertNil(active)
        let history = try await repo.fetchRecentSessions(limit: 5)
        XCTAssertEqual(history.first?.state, .failed)
        let hasSessionShield = await shields.hasActiveShields(scope: .studySession)
        XCTAssertFalse(hasSessionShield)
    }

    func testEndingSessionOrStartingBreakPreservesOverlappingScheduleShields() async throws {
        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        // 2026-05-11 10:00 UTC (Monday)
        let start = try XCTUnwrap(DateComponents(calendar: utcCal, year: 2026, month: 5, day: 11, hour: 10, minute: 0).date)
        let clock = MutableTestClock(now: start)
        let repo = InMemoryStudySessionRepository()
        let auth = MockAuthorizer(state: .approved)
        let selection = MockSelectionStore(summary: LocalSelectionSummary(applicationCount: 1, categoryCount: 1, webDomainCount: 0, updatedAt: start))
        let shields = MockScopedShieldEnforcer()
        let monitor = MockScheduleMonitor()
        let notifications = MockNotificationScheduler()

        let coordinator = SessionEngineCoordinator(
            repository: repo,
            authorizer: auth,
            selectionStore: selection,
            shieldEnforcer: shields,
            scheduleMonitor: monitor,
            notificationScheduler: notifications,
            clock: clock,
            calendar: utcCal
        )

        let schedule = try await coordinator.createSchedule(
            CreateFocusScheduleInput(
                title: "Morning Block",
                mode: .deepStudy,
                startHour: 9,
                startMinute: 0,
                endHour: 12,
                endMinute: 0,
                weekdaysMask: FocusScheduleDTO.allWeekdaysMask
            )
        )

        let hasScheduleInitially = await shields.hasActiveShields(scope: .schedule(schedule.id))
        XCTAssertTrue(hasScheduleInitially)

        let started = try await coordinator.startSession(
            StartStudySessionInput(
                mode: .lecture,
                blockMinutes: 90,
                breakMinutes: 15,
                blockDistractions: true,
                breakShieldPolicy: .liftSessionShields
            )
        )
        XCTAssertEqual(started.activeSession?.state, .active)
        let hasSessionAfterStart = await shields.hasActiveShields(scope: .studySession)
        XCTAssertTrue(hasSessionAfterStart)

        // Advance 45m -> enter break with `.liftSessionShields`
        clock.now = start.addingTimeInterval(2700)
        let onBreak = try await coordinator.startBreak()
        XCTAssertEqual(onBreak.activeSession?.state, .onBreak)
        let hasSessionOnBreak = await shields.hasActiveShields(scope: .studySession)
        let hasScheduleOnBreak = await shields.hasActiveShields(scope: .schedule(schedule.id))
        XCTAssertFalse(hasSessionOnBreak)
        XCTAssertTrue(hasScheduleOnBreak)

        // Advance 15m -> resume focus -> advance 15m -> complete
        clock.now = start.addingTimeInterval(3600)
        _ = try await coordinator.resumeFocusBlock()
        let hasSessionAfterResume = await shields.hasActiveShields(scope: .studySession)
        XCTAssertTrue(hasSessionAfterResume)

        clock.now = start.addingTimeInterval(4500)
        let completed = try await coordinator.finishSession(kind: .completed)
        XCTAssertNil(completed.activeSession)

        let hasSessionAfterEnd = await shields.hasActiveShields(scope: .studySession)
        let hasScheduleAfterEnd = await shields.hasActiveShields(scope: .schedule(schedule.id))
        XCTAssertFalse(hasSessionAfterEnd)
        XCTAssertTrue(hasScheduleAfterEnd)

        let dayKey = StudySessionStateMachine.calendarDayKey(for: start, calendar: utcCal)
        let totalFocus = try await repo.fetchTotalFocusedSeconds(calendarDayKey: dayKey)
        let totalBreak = try await repo.fetchTotalBreakSeconds(calendarDayKey: dayKey)
        XCTAssertEqual(totalFocus, 3600)
        XCTAssertEqual(totalBreak, 900)
    }

    func testLaunchReconciliationCapsExpiredBlockInsteadOfFabricatingHours() async throws {
        let start = Date(timeIntervalSince1970: 1_750_000_000)
        let clock = MutableTestClock(now: start)
        let repo = InMemoryStudySessionRepository()
        let coordinator = SessionEngineCoordinator(
            repository: repo,
            authorizer: MockAuthorizer(state: .approved),
            selectionStore: MockSelectionStore(summary: LocalSelectionSummary(applicationCount: 1, categoryCount: 0, webDomainCount: 0, updatedAt: start)),
            shieldEnforcer: MockScopedShieldEnforcer(),
            scheduleMonitor: MockScheduleMonitor(),
            notificationScheduler: MockNotificationScheduler(),
            clock: clock
        )

        _ = try await coordinator.startSession(
            StartStudySessionInput(mode: .dsaPractice, blockMinutes: 25, breakMinutes: 5, blockDistractions: true)
        )

        // Simulate app force-quit and relaunch 6 hours later
        clock.now = start.addingTimeInterval(6 * 3600)
        let reconciled = try await coordinator.reconcileOnLaunch()
        XCTAssertNil(reconciled.activeSession)
        XCTAssertFalse(reconciled.hasSessionShields)

        let history = try await repo.fetchRecentSessions(limit: 1)
        let session = try XCTUnwrap(history.first)
        XCTAssertEqual(session.state, .completed)
        XCTAssertEqual(session.focusedSeconds, 25 * 60)
        XCTAssertEqual(session.endedAt, start.addingTimeInterval(25 * 60))
    }

    func testOverlappingSessionCreationThrows() async throws {
        let start = Date(timeIntervalSince1970: 1_750_000_000)
        let coordinator = SessionEngineCoordinator(
            repository: InMemoryStudySessionRepository(),
            authorizer: MockAuthorizer(state: .notDetermined),
            selectionStore: MockSelectionStore(summary: .empty()),
            shieldEnforcer: MockScopedShieldEnforcer(),
            scheduleMonitor: MockScheduleMonitor(),
            notificationScheduler: MockNotificationScheduler(),
            clock: MutableTestClock(now: start)
        )

        _ = try await coordinator.startSession(
            StartStudySessionInput(mode: .revision, blockMinutes: 45, blockDistractions: false)
        )

        do {
            _ = try await coordinator.startSession(
                StartStudySessionInput(mode: .custom, blockMinutes: 25, blockDistractions: false)
            )
            XCTFail("Expected activeSessionAlreadyExists")
        } catch let error as StudySessionError {
            XCTAssertEqual(error, .activeSessionAlreadyExists)
        }
    }
}

// MARK: - Test Doubles

private final class MutableTestClock: FocusClock, @unchecked Sendable {
    var now: Date
    init(now: Date) { self.now = now }
}

private actor MockScopedShieldEnforcer: ScopedShieldEnforcing {
    private var activeScopes: Set<EnforcementScope> = []
    private let failScopes: Set<EnforcementScope>

    init(failScopes: Set<EnforcementScope> = []) {
        self.failScopes = failScopes
    }

    func applyShields(scope: EnforcementScope) async throws {
        if failScopes.contains(scope) {
            throw NSError(domain: "TestShield", code: 1, userInfo: [NSLocalizedDescriptionKey: "Simulated failure"])
        }
        activeScopes.insert(scope)
    }

    func clearShields(scope: EnforcementScope) async throws {
        activeScopes.remove(scope)
    }

    func hasActiveShields(scope: EnforcementScope) async -> Bool {
        activeScopes.contains(scope)
    }
}

private actor MockScheduleMonitor: DeviceActivityScheduleMonitoring {
    private(set) var syncedSchedules: [FocusScheduleDTO] = []
    func syncSchedules(_ schedules: [FocusScheduleDTO]) async throws {
        syncedSchedules = schedules
    }
}

private actor MockNotificationScheduler: StudyNotificationScheduling {
    func scheduleIntervalEndNotification(sessionID: UUID, mode: StudySessionMode, isBreak: Bool, endsAt: Date) async {}
    func cancelNotifications(sessionID: UUID) async {}
}

private actor InMemoryStudySessionRepository: StudySessionRepository {
    private var sessions: [UUID: StudySessionDTO] = [:]
    private var schedules: [UUID: FocusScheduleDTO] = [:]
    private var events: [UUID: ProgressEventDTO] = [:]
    private var settings = FocusSettingsDTO(metadata: RecordMetadata(createdAt: Date(timeIntervalSince1970: 1_750_000_000), updatedAt: Date(timeIntervalSince1970: 1_750_000_000)))

    func fetchActiveSession() async throws -> StudySessionDTO? {
        sessions.values.first { $0.state.isOngoing }
    }

    func fetchSession(id: UUID) async throws -> StudySessionDTO? {
        sessions[id]
    }

    func fetchRecentSessions(limit: Int) async throws -> [StudySessionDTO] {
        Array(sessions.values.sorted { $0.startedAt > $1.startedAt }.prefix(limit))
    }

    func saveSession(_ session: StudySessionDTO) async throws -> StudySessionDTO {
        sessions[session.id] = session
        return session
    }

    func fetchSettings() async throws -> FocusSettingsDTO {
        settings
    }

    func updateSettings(_ settings: FocusSettingsDTO) async throws -> FocusSettingsDTO {
        self.settings = settings
        return settings
    }

    func fetchSchedules(includeDisabled: Bool) async throws -> [FocusScheduleDTO] {
        schedules.values
            .filter { !$0.metadata.isDeleted && (includeDisabled || $0.isEnabled) }
            .sorted { ($0.startHour, $0.startMinute) < ($1.startHour, $1.startMinute) }
    }

    func createSchedule(_ input: CreateFocusScheduleInput) async throws -> FocusScheduleDTO {
        let now = Date()
        let dto = FocusScheduleDTO(
            title: input.title,
            mode: input.mode,
            startHour: input.startHour,
            startMinute: input.startMinute,
            endHour: input.endHour,
            endMinute: input.endMinute,
            weekdaysMask: input.weekdaysMask,
            isEnabled: input.isEnabled,
            subjectID: input.subjectID,
            lectureID: input.lectureID,
            dsaProblemID: input.dsaProblemID,
            metadata: RecordMetadata(createdAt: now, updatedAt: now)
        )
        schedules[dto.id] = dto
        return dto
    }

    func updateSchedule(_ input: UpdateFocusScheduleInput) async throws -> FocusScheduleDTO {
        var existing = schedules[input.id]!
        existing.title = input.title
        existing.mode = input.mode
        existing.startHour = input.startHour
        existing.startMinute = input.startMinute
        existing.endHour = input.endHour
        existing.endMinute = input.endMinute
        existing.weekdaysMask = input.weekdaysMask
        existing.isEnabled = input.isEnabled
        existing.subjectID = input.subjectID
        existing.lectureID = input.lectureID
        existing.dsaProblemID = input.dsaProblemID
        schedules[existing.id] = existing
        return existing
    }

    func deleteSchedule(id: UUID) async throws {
        schedules.removeValue(forKey: id)
    }

    func recordProgressEvent(_ event: ProgressEventDTO) async throws -> ProgressEventDTO {
        events[event.id] = event
        return event
    }

    func fetchProgressEvents(calendarDayKey: String) async throws -> [ProgressEventDTO] {
        events.values.filter { $0.calendarDayKey == calendarDayKey }
    }

    func fetchProgressEvents(sinceDayKey: String?) async throws -> [ProgressEventDTO] {
        events.values
            .filter { !$0.metadata.isDeleted && (sinceDayKey == nil || $0.calendarDayKey >= sinceDayKey!) }
            .sorted { $0.occurredAt < $1.occurredAt }
    }

    func fetchSessions(since: Date?) async throws -> [StudySessionDTO] {
        sessions.values
            .filter { !$0.metadata.isDeleted && (since == nil || $0.startedAt >= since!) }
            .sorted { $0.startedAt > $1.startedAt }
    }

    func fetchTotalFocusedSeconds(calendarDayKey: String) async throws -> Int {
        events.values
            .filter { $0.calendarDayKey == calendarDayKey && $0.kind == .focusBlockCompleted }
            .reduce(0) { $0 + $1.durationSeconds }
    }

    func fetchTotalBreakSeconds(calendarDayKey: String) async throws -> Int {
        events.values
            .filter { $0.calendarDayKey == calendarDayKey && $0.kind == .breakBlockCompleted }
            .reduce(0) { $0 + $1.durationSeconds }
    }
}

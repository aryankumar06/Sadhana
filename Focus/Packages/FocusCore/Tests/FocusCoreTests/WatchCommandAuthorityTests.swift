@testable import FocusCore
import Foundation
import XCTest

final class WatchCommandAuthorityTests: XCTestCase {
    func testSettingsExtendAppearanceThemeFontAndRevisionPresetDefaults() {
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        let settings = FocusSettingsDTO(metadata: RecordMetadata(createdAt: now, updatedAt: now))

        XCTAssertEqual(settings.appearanceMode, .system)
        XCTAssertEqual(settings.themeColor, .blue)
        XCTAssertEqual(settings.fontScale, .standard)
        XCTAssertTrue(settings.showTimerSeconds)
        XCTAssertTrue(settings.hapticsEnabled)
        XCTAssertFalse(settings.autoBlockOnFocusStart)
        XCTAssertEqual(settings.revisionPreset, .standard)
        XCTAssertEqual(DSARevisionPreset.intensive.intervals, [1, 2, 5, 10, 21])
    }

    func testWatchCodecRoundTripsCommandsAcknowledgementsAndContext() throws {
        let now = Date(timeIntervalSince1970: 1_750_100_000)
        let command = WatchCommandRequest(
            action: .startSession,
            mode: .dsaPractice,
            durationMinutes: 60,
            breakMinutes: 15,
            blockDistractions: true,
            issuedAt: now
        )
        let commandData = try WatchConnectivityCodec.encode(command)
        let decodedCommand = try WatchConnectivityCodec.decode(WatchCommandRequest.self, from: commandData)
        XCTAssertEqual(decodedCommand, command)

        let context = WatchCompanionContext(
            generatedAt: now,
            sessionID: UUID(),
            sessionTitle: "DSA Practice",
            sessionState: .active,
            sessionMode: .dsaPractice,
            intervalStartedAt: now,
            intervalEndsAt: now.addingTimeInterval(3600),
            focusedSecondsInSession: 120,
            breakSecondsInSession: 0,
            todayFocusedSeconds: 1800,
            todayBreakSeconds: 300,
            dailyGoalSeconds: 21_600,
            currentStreakDays: 4,
            defaultSessionMinutes: 60,
            defaultBreakMinutes: 15,
            strictMode: true,
            hapticsEnabled: true,
            shieldsActive: true,
            blockingReadyOnPhone: true
        )
        let ack = WatchCommandAcknowledgement(
            commandID: command.commandID,
            action: .startSession,
            status: .accepted,
            message: nil,
            processedAt: now,
            context: context
        )
        let ackData = try WatchConnectivityCodec.encode(ack)
        let decodedAck = try WatchConnectivityCodec.decode(WatchCommandAcknowledgement.self, from: ackData)
        XCTAssertEqual(decodedAck, ack)
    }

    func testWatchStartSessionCommandPersistsEnforcesAndPushesAcknowledgedContext() async throws {
        let start = Date(timeIntervalSince1970: 1_750_200_000)
        let clock = TestWatchClock(now: start)
        let repo = TestWatchSessionRepository(initialNow: start)
        let auth = TestWatchAuthorizer(state: .approved)
        let selection = TestWatchSelectionStore(summary: LocalSelectionSummary(applicationCount: 3, categoryCount: 0, webDomainCount: 0, updatedAt: start))
        let shields = TestWatchShieldEnforcer()
        let monitor = TestWatchScheduleMonitor()
        let notifications = TestWatchNotificationScheduler()
        let phoneTransport = MockPhoneWatchTransport()

        let sessionCoordinator = SessionEngineCoordinator(
            repository: repo,
            authorizer: auth,
            selectionStore: selection,
            shieldEnforcer: shields,
            scheduleMonitor: monitor,
            notificationScheduler: notifications,
            clock: clock
        )
        let authority = WatchCommandAuthorityCoordinator(
            sessionCoordinator: sessionCoordinator,
            sessionRepository: repo,
            authorizer: auth,
            selectionStore: selection,
            shieldEnforcer: shields,
            phoneTransport: phoneTransport,
            clock: clock
        )

        let command = WatchCommandRequest(
            action: .startSession,
            mode: .deepStudy,
            durationMinutes: 45,
            breakMinutes: 10,
            blockDistractions: true,
            issuedAt: start
        )
        let ack = await authority.handleCommand(command)

        XCTAssertEqual(ack.status, .accepted)
        XCTAssertEqual(ack.context.sessionState, .active)
        XCTAssertEqual(ack.context.sessionMode, .deepStudy)
        XCTAssertTrue(ack.context.shieldsActive)

        let active = try await repo.fetchActiveSession()
        XCTAssertEqual(active?.source, .watch)
        XCTAssertEqual(active?.plannedBlockSeconds, 45 * 60)

        let pushed = await phoneTransport.pushedContexts
        XCTAssertEqual(pushed.last?.sessionID, active?.id)
        let shieldsApplied = await shields.hasActiveShields(scope: .studySession)
        XCTAssertTrue(shieldsApplied)

        clock.advance(by: 20 * 60)
        let completeAck = await authority.handleCommand(
            WatchCommandRequest(action: .completeSession, issuedAt: clock.now)
        )
        XCTAssertEqual(completeAck.status, .accepted)
        XCTAssertNil(completeAck.context.sessionID)
        XCTAssertEqual(completeAck.context.todayFocusedSeconds, 20 * 60)
        let shieldsStillApplied = await shields.hasActiveShields(scope: .studySession)
        XCTAssertFalse(shieldsStillApplied)
    }

    func testDuplicateAndStaleWatchCommandsAreRejectedDeterministically() async throws {
        let start = Date(timeIntervalSince1970: 1_750_300_000)
        let clock = TestWatchClock(now: start)
        let repo = TestWatchSessionRepository(initialNow: start)
        let auth = TestWatchAuthorizer(state: .approved)
        let selection = TestWatchSelectionStore(summary: LocalSelectionSummary(applicationCount: 1, categoryCount: 0, webDomainCount: 0, updatedAt: start))
        let shields = TestWatchShieldEnforcer()
        let monitor = TestWatchScheduleMonitor()
        let notifications = TestWatchNotificationScheduler()

        let sessionCoordinator = SessionEngineCoordinator(
            repository: repo,
            authorizer: auth,
            selectionStore: selection,
            shieldEnforcer: shields,
            scheduleMonitor: monitor,
            notificationScheduler: notifications,
            clock: clock
        )
        let authority = WatchCommandAuthorityCoordinator(
            sessionCoordinator: sessionCoordinator,
            sessionRepository: repo,
            authorizer: auth,
            selectionStore: selection,
            shieldEnforcer: shields,
            clock: clock
        )

        let staleCommand = WatchCommandRequest(
            action: .startSession,
            mode: .lecture,
            durationMinutes: 60,
            blockDistractions: false,
            issuedAt: start.addingTimeInterval(-600),
            expiresAt: start.addingTimeInterval(-30)
        )
        let staleAck = await authority.handleCommand(staleCommand)
        XCTAssertEqual(staleAck.status, .rejectedStale)
        let activeAfterStale = try await repo.fetchActiveSession()
        XCTAssertNil(activeAfterStale)

        let commandID = UUID()
        let first = WatchCommandRequest(
            commandID: commandID,
            action: .startSession,
            mode: .dsaPractice,
            durationMinutes: 50,
            blockDistractions: false,
            issuedAt: start
        )
        let firstAck = await authority.handleCommand(first)
        XCTAssertEqual(firstAck.status, .accepted)

        _ = await authority.handleCommand(WatchCommandRequest(action: .completeSession, issuedAt: start.addingTimeInterval(60)))

        let replayAck = await authority.handleCommand(first)
        XCTAssertEqual(replayAck.status, .rejectedDuplicate)
        let activeAfterReplay = try await repo.fetchActiveSession()
        XCTAssertNil(activeAfterReplay)
    }

    func testWatchCompanionNeverShowsUnacknowledgedActiveSessionWhenPhoneDisconnectedOrSlow() async {
        let start = Date(timeIntervalSince1970: 1_750_400_000)
        let clock = TestWatchClock(now: start)
        let clientTransport = MockWatchClientTransport()
        await clientTransport.setReachable(false)

        let watchStore = WatchCompanionStateStore(
            transport: clientTransport,
            initialContext: .idlePlaceholder(at: start),
            clock: clock
        )

        let offlineState = await watchStore.dispatchCommand(
            action: .startSession,
            mode: .deepStudy,
            durationMinutes: 90
        )
        XCTAssertFalse(offlineState.isConfirmedOngoing)
        XCTAssertTrue(offlineState.isAwaitingPhoneConfirmation)
        XCTAssertTrue(offlineState.isQueuedOfflineCommand)

        let staleContext = WatchCompanionContext(
            generatedAt: start.addingTimeInterval(-100),
            sessionID: UUID(),
            sessionState: .active,
            sessionMode: .custom
        )
        let afterStaleContext = await watchStore.receiveAuthoritativeContext(staleContext)
        XCTAssertFalse(afterStaleContext.isConfirmedOngoing)

        let confirmedContext = WatchCompanionContext(
            generatedAt: start.addingTimeInterval(5),
            sessionID: UUID(),
            sessionTitle: "Deep Study",
            sessionState: .active,
            sessionMode: .deepStudy,
            intervalStartedAt: start.addingTimeInterval(5),
            intervalEndsAt: start.addingTimeInterval(5 + 90 * 60)
        )
        let afterAck = await watchStore.receiveAuthoritativeContext(confirmedContext)
        XCTAssertTrue(afterAck.isConfirmedOngoing)
        XCTAssertFalse(afterAck.isAwaitingPhoneConfirmation)
        XCTAssertFalse(afterAck.isQueuedOfflineCommand)
    }
}

private final class TestWatchClock: FocusClock, @unchecked Sendable {
    var now: Date
    init(now: Date) { self.now = now }
    func advance(by seconds: TimeInterval) { now = now.addingTimeInterval(seconds) }
}

private actor TestWatchAuthorizer: FamilyControlsAuthorizing {
    let state: AuthorizationState
    init(state: AuthorizationState) { self.state = state }
    func currentAuthorizationState() async -> AuthorizationState { state }
    func requestIndividualAuthorization() async throws -> AuthorizationState { state }
    nonisolated func authorizationStateStream() -> AsyncStream<AuthorizationState> {
        let initialState = state
        return AsyncStream { continuation in
            continuation.yield(initialState)
            continuation.finish()
        }
    }
}

private actor TestWatchSelectionStore: AppSelectionPersisting {
    private var summary: LocalSelectionSummary
    init(summary: LocalSelectionSummary) {
        self.summary = summary
    }
    func loadSelectionSummary() async throws -> (summary: LocalSelectionSummary, storage: StorageLocation) {
        (summary, .appGroup(identifier: "group.dev.sadhana.focus"))
    }
    func clearSelection() async throws {
        summary = .empty(at: Date())
    }
}

private actor TestWatchShieldEnforcer: ScopedShieldEnforcing {
    private var activeScopes: Set<EnforcementScope> = []
    func applyShields(scope: EnforcementScope) async throws { activeScopes.insert(scope) }
    func clearShields(scope: EnforcementScope) async throws { activeScopes.remove(scope) }
    func hasActiveShields(scope: EnforcementScope) async -> Bool { activeScopes.contains(scope) }
}

private actor TestWatchScheduleMonitor: DeviceActivityScheduleMonitoring {
    func syncSchedules(_ schedules: [FocusScheduleDTO]) async throws {}
}

private actor TestWatchNotificationScheduler: StudyNotificationScheduling {
    func scheduleIntervalEndNotification(sessionID: UUID, mode: StudySessionMode, isBreak: Bool, endsAt: Date) async {}
    func cancelNotifications(sessionID: UUID) async {}
}

private actor TestWatchSessionRepository: StudySessionRepository {
    private var sessions: [UUID: StudySessionDTO] = [:]
    private var schedules: [UUID: FocusScheduleDTO] = [:]
    private var events: [UUID: ProgressEventDTO] = [:]
    private var settings: FocusSettingsDTO

    init(initialNow: Date) {
        self.settings = FocusSettingsDTO(metadata: RecordMetadata(createdAt: initialNow, updatedAt: initialNow))
    }

    func fetchActiveSession() async throws -> StudySessionDTO? {
        sessions.values.first { $0.state.isOngoing && !$0.metadata.isDeleted }
    }

    func fetchSession(id: UUID) async throws -> StudySessionDTO? { sessions[id] }
    func fetchRecentSessions(limit: Int) async throws -> [StudySessionDTO] {
        Array(sessions.values.sorted { $0.startedAt > $1.startedAt }.prefix(limit))
    }
    func saveSession(_ session: StudySessionDTO) async throws -> StudySessionDTO {
        sessions[session.id] = session
        return session
    }
    func fetchSettings() async throws -> FocusSettingsDTO { settings }
    func updateSettings(_ settings: FocusSettingsDTO) async throws -> FocusSettingsDTO {
        self.settings = settings
        return settings
    }
    func fetchSchedules(includeDisabled: Bool) async throws -> [FocusScheduleDTO] {
        schedules.values.filter { !$0.metadata.isDeleted && (includeDisabled || $0.isEnabled) }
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
            metadata: RecordMetadata(createdAt: now, updatedAt: now)
        )
        schedules[dto.id] = dto
        return dto
    }
    func updateSchedule(_ input: UpdateFocusScheduleInput) async throws -> FocusScheduleDTO {
        var existing = schedules[input.id]!
        existing.title = input.title
        schedules[existing.id] = existing
        return existing
    }
    func deleteSchedule(id: UUID) async throws { schedules.removeValue(forKey: id) }
    func recordProgressEvent(_ event: ProgressEventDTO) async throws -> ProgressEventDTO {
        events[event.id] = event
        return event
    }
    func fetchProgressEvents(calendarDayKey: String) async throws -> [ProgressEventDTO] {
        events.values.filter { $0.calendarDayKey == calendarDayKey }
    }
    func fetchProgressEvents(sinceDayKey: String?) async throws -> [ProgressEventDTO] {
        events.values.filter { !$0.metadata.isDeleted && (sinceDayKey == nil || $0.calendarDayKey >= sinceDayKey!) }
            .sorted { $0.occurredAt < $1.occurredAt }
    }
    func fetchSessions(since: Date?) async throws -> [StudySessionDTO] {
        sessions.values.filter { !$0.metadata.isDeleted && (since == nil || $0.startedAt >= since!) }
            .sorted { $0.startedAt > $1.startedAt }
    }
    func fetchTotalFocusedSeconds(calendarDayKey: String) async throws -> Int {
        events.values.filter { $0.calendarDayKey == calendarDayKey && $0.kind == .focusBlockCompleted }
            .reduce(0) { $0 + $1.durationSeconds }
    }
    func fetchTotalBreakSeconds(calendarDayKey: String) async throws -> Int {
        events.values.filter { $0.calendarDayKey == calendarDayKey && $0.kind == .breakBlockCompleted }
            .reduce(0) { $0 + $1.durationSeconds }
    }
}

private actor MockPhoneWatchTransport: WatchConnectivityPhoneTransport {
    private(set) var pushedContexts: [WatchCompanionContext] = []

    func pushApplicationContext(_ context: WatchCompanionContext) async {
        pushedContexts.append(context)
    }

    func currentReachabilitySnapshot() async -> WatchReachabilitySnapshot {
        WatchReachabilitySnapshot(
            isSupported: true,
            isPaired: true,
            isWatchAppInstalled: true,
            isReachable: true,
            activationStateLabel: "Activated",
            lastContextSyncedAt: pushedContexts.last?.generatedAt
        )
    }
}

private actor MockWatchClientTransport: WatchCompanionClientTransport {
    private var reachable = true
    private(set) var queuedCommands: [WatchCommandRequest] = []
    var nextAck: WatchCommandAcknowledgement?

    func setReachable(_ reachable: Bool) {
        self.reachable = reachable
    }

    func sendInteractiveCommand(_ command: WatchCommandRequest) async throws -> WatchCommandAcknowledgement {
        if let nextAck {
            return nextAck
        }
        throw NSError(domain: "WatchMock", code: 1, userInfo: [NSLocalizedDescriptionKey: "Not reachable"])
    }

    func queueTransferCommand(_ command: WatchCommandRequest) async throws {
        queuedCommands.append(command)
    }

    func currentReachabilitySnapshot() async -> WatchReachabilitySnapshot {
        WatchReachabilitySnapshot(
            isSupported: true,
            isPaired: true,
            isWatchAppInstalled: true,
            isReachable: reachable,
            activationStateLabel: reachable ? "Reachable" : "Queued"
        )
    }
}

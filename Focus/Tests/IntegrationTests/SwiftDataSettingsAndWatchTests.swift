import FocusCore
import Foundation
import SwiftData
import XCTest
@testable import FocusiOS

final class SwiftDataSettingsAndWatchTests: XCTestCase {
    private var tempDirectory: URL!

    override func setUpWithError() throws {
        tempDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("FocusSettingsWatchTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDirectory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempDirectory)
    }

    func testExtendedSettingsPersistAcrossSwiftDataContainerReload() async throws {
        let storeURL = tempDirectory.appendingPathComponent("settings_relaunch.sqlite")
        let fixedNow = Date(timeIntervalSince1970: 1_750_600_000)
        let clock = MutableIntegrationClock(now: fixedNow)

        let initialContainer = try FocusModelContainerFactory.atURL(storeURL)
        let repo = SwiftDataSessionRepository(modelContainer: initialContainer, clock: clock, originDeviceID: "iphone-1")
        let defaults = try await repo.fetchSettings()
        XCTAssertEqual(defaults.themeColor, .blue)

        var updated = defaults
        updated.dailyFocusGoalSeconds = 8 * 3600
        updated.defaultSessionMinutes = 50
        updated.defaultBreakMinutes = 10
        updated.strictMode = true
        updated.appearanceMode = .dark
        updated.themeColor = .teal
        updated.fontScale = .extraLarge
        updated.showTimerSeconds = false
        updated.hapticsEnabled = false
        updated.autoBlockOnFocusStart = true
        updated.revisionPreset = .intensive
        _ = try await repo.updateSettings(updated)

        // Simulate app relaunch with a fresh ModelContainer pointing at the same SQLite database
        let relaunchedContainer = try FocusModelContainerFactory.atURL(storeURL)
        let relaunchedRepo = SwiftDataSessionRepository(modelContainer: relaunchedContainer, clock: clock, originDeviceID: "iphone-1")
        let persisted = try await relaunchedRepo.fetchSettings()

        XCTAssertEqual(persisted.dailyFocusGoalSeconds, 8 * 3600)
        XCTAssertEqual(persisted.defaultSessionMinutes, 50)
        XCTAssertEqual(persisted.defaultBreakMinutes, 10)
        XCTAssertTrue(persisted.strictMode)
        XCTAssertEqual(persisted.appearanceMode, .dark)
        XCTAssertEqual(persisted.themeColor, .teal)
        XCTAssertEqual(persisted.fontScale, .extraLarge)
        XCTAssertFalse(persisted.showTimerSeconds)
        XCTAssertFalse(persisted.hapticsEnabled)
        XCTAssertTrue(persisted.autoBlockOnFocusStart)
        XCTAssertEqual(persisted.revisionPreset, .intensive)
    }

    func testWatchCommandAuthorityDrivesRealSwiftDataSessionLifecycleAndRejectsStaleDuplicates() async throws {
        let storeURL = tempDirectory.appendingPathComponent("watch_authority.sqlite")
        let start = Date(timeIntervalSince1970: 1_750_700_000)
        let clock = MutableIntegrationClock(now: start)
        let container = try FocusModelContainerFactory.atURL(storeURL)

        let sessionRepo = SwiftDataSessionRepository(modelContainer: container, clock: clock, originDeviceID: "iphone-1")
        let auth = StubIntegrationAuthorizer(state: .approved)
        let selection = StubIntegrationSelectionStore(summary: LocalSelectionSummary(applicationCount: 2, categoryCount: 0, webDomainCount: 0, updatedAt: start))
        let shields = StubIntegrationShieldEnforcer()
        let monitor = StubIntegrationScheduleMonitor()
        let notifications = StubIntegrationNotificationScheduler()

        let sessionCoordinator = SessionEngineCoordinator(
            repository: sessionRepo,
            authorizer: auth,
            selectionStore: selection,
            shieldEnforcer: shields,
            scheduleMonitor: monitor,
            notificationScheduler: notifications,
            clock: clock
        )
        let transport = RecordingPhoneTransport()
        let authority = WatchCommandAuthorityCoordinator(
            sessionCoordinator: sessionCoordinator,
            sessionRepository: sessionRepo,
            authorizer: auth,
            selectionStore: selection,
            shieldEnforcer: shields,
            phoneTransport: transport,
            clock: clock
        )

        // Start session from Watch
        let startCmd = WatchCommandRequest(
            action: .startSession,
            mode: .lecture,
            durationMinutes: 60,
            breakMinutes: 15,
            blockDistractions: true,
            issuedAt: start
        )
        let startAck = await authority.handleCommand(startCmd)
        XCTAssertEqual(startAck.status, .accepted)
        XCTAssertEqual(startAck.context.sessionState, .active)
        XCTAssertTrue(startAck.context.shieldsActive)

        // Duplicate start command replay -> rejectedDuplicate
        let dupAck = await authority.handleCommand(startCmd)
        XCTAssertEqual(dupAck.status, .rejectedDuplicate)

        // Advance 25m -> Break from Watch
        clock.advance(by: 25 * 60)
        let breakAck = await authority.handleCommand(WatchCommandRequest(action: .startBreak, issuedAt: clock.now))
        XCTAssertEqual(breakAck.status, .accepted)
        XCTAssertEqual(breakAck.context.sessionState, .onBreak)

        // Stale resume command -> rejectedStale, session remains onBreak
        let staleResume = WatchCommandRequest(
            action: .resumeFocus,
            issuedAt: clock.now.addingTimeInterval(-600),
            expiresAt: clock.now.addingTimeInterval(-10)
        )
        let staleAck = await authority.handleCommand(staleResume)
        XCTAssertEqual(staleAck.status, .rejectedStale)

        // Valid resume & complete
        let resumeAck = await authority.handleCommand(WatchCommandRequest(action: .resumeFocus, issuedAt: clock.now))
        XCTAssertEqual(resumeAck.status, .accepted)
        XCTAssertEqual(resumeAck.context.sessionState, .active)

        clock.advance(by: 10 * 60)
        let completeAck = await authority.handleCommand(WatchCommandRequest(action: .completeSession, issuedAt: clock.now))
        XCTAssertEqual(completeAck.status, .accepted)
        XCTAssertNil(completeAck.context.sessionID)
        XCTAssertEqual(completeAck.context.todayFocusedSeconds, 35 * 60)
        let pushedCount = await transport.pushedContexts.count
        XCTAssertGreaterThanOrEqual(pushedCount, 4)
    }
}

private final class MutableIntegrationClock: FocusClock, @unchecked Sendable {
    var now: Date
    init(now: Date) { self.now = now }
    func advance(by seconds: TimeInterval) { now = now.addingTimeInterval(seconds) }
}

private actor StubIntegrationAuthorizer: FamilyControlsAuthorizing {
    let state: AuthorizationState
    init(state: AuthorizationState) { self.state = state }
    func currentAuthorizationState() async -> AuthorizationState { state }
    func requestIndividualAuthorization() async throws -> AuthorizationState { state }
    nonisolated func authorizationStateStream() -> AsyncStream<AuthorizationState> {
        let value = state
        return AsyncStream { continuation in
            continuation.yield(value)
            continuation.finish()
        }
    }
}

private actor StubIntegrationSelectionStore: AppSelectionPersisting {
    private var summary: LocalSelectionSummary
    init(summary: LocalSelectionSummary) { self.summary = summary }
    func loadSelectionSummary() async throws -> (summary: LocalSelectionSummary, storage: StorageLocation) {
        (summary, .appGroup(identifier: "group.dev.sadhana.focus"))
    }
    func clearSelection() async throws { summary = .empty(at: Date()) }
}

private actor StubIntegrationShieldEnforcer: ScopedShieldEnforcing {
    private var active: Set<EnforcementScope> = []
    func applyShields(scope: EnforcementScope) async throws { active.insert(scope) }
    func clearShields(scope: EnforcementScope) async throws { active.remove(scope) }
    func hasActiveShields(scope: EnforcementScope) async -> Bool { active.contains(scope) }
}

private actor StubIntegrationScheduleMonitor: DeviceActivityScheduleMonitoring {
    func syncSchedules(_ schedules: [FocusScheduleDTO]) async throws {}
}

private actor StubIntegrationNotificationScheduler: StudyNotificationScheduling {
    func scheduleIntervalEndNotification(sessionID: UUID, mode: StudySessionMode, isBreak: Bool, endsAt: Date) async {}
    func cancelNotifications(sessionID: UUID) async {}
}

private actor RecordingPhoneTransport: WatchConnectivityPhoneTransport {
    private(set) var pushedContexts: [WatchCompanionContext] = []

    func pushApplicationContext(_ context: WatchCompanionContext) async {
        pushedContexts.append(context)
    }

    func currentReachabilitySnapshot() async -> WatchReachabilitySnapshot {
        WatchReachabilitySnapshot(isSupported: true, isPaired: true, isWatchAppInstalled: true, isReachable: true, activationStateLabel: "Activated")
    }
}

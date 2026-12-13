import FocusCore
import Foundation
import XCTest

final class FocusBlockingCoordinatorTests: XCTestCase {
    private let baseDate = Date(timeIntervalSince1970: 1_700_000_000)

    private func nonEmptySummary(apps: Int = 2, categories: Int = 1, domains: Int = 0) -> LocalSelectionSummary {
        LocalSelectionSummary(
            applicationCount: apps,
            categoryCount: categories,
            webDomainCount: domains,
            updatedAt: baseDate
        )
    }

    // MARK: - Authorization

    func testRequestAuthorizationApprovedReconcilesCleanly() async {
        let authorizer = MockAuthorizer(state: .notDetermined, requestResult: .success(.approved))
        let selectionStore = MockSelectionStore(summary: nonEmptySummary())
        let shieldEnforcer = MockShieldEnforcer(active: false)
        let snapshotStore = MockSnapshotStore(snapshot: nil)
        let coordinator = FocusBlockingCoordinator(
            authorizer: authorizer,
            selectionStore: selectionStore,
            shieldEnforcer: shieldEnforcer,
            snapshotStore: snapshotStore,
            clock: ConstantFocusClock(baseDate)
        )

        let state = await coordinator.requestAuthorization()

        XCTAssertEqual(state.authorizationState, .approved)
        XCTAssertEqual(state.selectionSummary, nonEmptySummary())
        XCTAssertFalse(state.isBlockingActive)
        XCTAssertEqual(state.lastReconciliation, .none)
        XCTAssertNil(state.lastError)
    }

    func testRequestAuthorizationDeniedSurfacesExplicitError() async {
        let authorizer = MockAuthorizer(state: .notDetermined, requestResult: .success(.denied))
        let coordinator = FocusBlockingCoordinator(
            authorizer: authorizer,
            selectionStore: MockSelectionStore(),
            shieldEnforcer: MockShieldEnforcer(),
            snapshotStore: MockSnapshotStore(),
            clock: ConstantFocusClock(baseDate)
        )

        let state = await coordinator.requestAuthorization()

        XCTAssertEqual(state.authorizationState, .denied)
        XCTAssertEqual(state.lastError, .authorizationDenied)
        XCTAssertFalse(state.isBlockingActive)
    }

    func testRequestAuthorizationUnavailableSurfacesExplicitError() async {
        let authorizer = MockAuthorizer(
            state: .notDetermined,
            requestResult: .success(.unavailable(reason: "Requires physical iPhone"))
        )
        let coordinator = FocusBlockingCoordinator(
            authorizer: authorizer,
            selectionStore: MockSelectionStore(),
            shieldEnforcer: MockShieldEnforcer(),
            snapshotStore: MockSnapshotStore(),
            clock: ConstantFocusClock(baseDate)
        )

        let state = await coordinator.requestAuthorization()

        XCTAssertEqual(state.authorizationState, .unavailable(reason: "Requires physical iPhone"))
        XCTAssertEqual(state.lastError, .authorizationUnavailable("Requires physical iPhone"))
    }

    func testRequestAuthorizationThrownErrorIsNotSwallowed() async {
        let authorizer = MockAuthorizer(
            state: .notDetermined,
            requestResult: .failure(StubError(message: "Authorization daemon unavailable"))
        )
        let coordinator = FocusBlockingCoordinator(
            authorizer: authorizer,
            selectionStore: MockSelectionStore(),
            shieldEnforcer: MockShieldEnforcer(),
            snapshotStore: MockSnapshotStore(),
            clock: ConstantFocusClock(baseDate)
        )

        let state = await coordinator.requestAuthorization()

        XCTAssertEqual(state.authorizationState, .failed(message: "Authorization daemon unavailable"))
        XCTAssertEqual(state.lastError, .authorizationFailed("Authorization daemon unavailable"))
    }

    func testLiveAuthorizationRevocationWhileBlockingClearsShieldsAndSnapshot() async {
        let authorizer = MockAuthorizer(state: .approved)
        let selectionStore = MockSelectionStore(summary: nonEmptySummary())
        let shieldEnforcer = MockShieldEnforcer(active: true)
        let snapshotStore = MockSnapshotStore(
            snapshot: .active(startedAt: baseDate, updatedAt: baseDate, selectionSummary: nonEmptySummary())
        )
        let coordinator = FocusBlockingCoordinator(
            authorizer: authorizer,
            selectionStore: selectionStore,
            shieldEnforcer: shieldEnforcer,
            snapshotStore: snapshotStore,
            clock: ConstantFocusClock(baseDate.addingTimeInterval(60))
        )

        _ = await coordinator.refreshAndReconcile()
        let state = await coordinator.handleAuthorizationStatusChanged(.denied)

        XCTAssertEqual(state.authorizationState, .denied)
        XCTAssertFalse(state.isBlockingActive)
        XCTAssertNil(state.blockingStartedAt)
        XCTAssertEqual(state.lastReconciliation, .clearedAfterAuthorizationRevocation)
        XCTAssertEqual(state.lastError, .authorizationRevoked)

        let shieldsActive = await shieldEnforcer.hasActiveShields()
        let clearCalls = await shieldEnforcer.clearCallCount
        let savedSnapshot = await snapshotStore.snapshot
        XCTAssertFalse(shieldsActive)
        XCTAssertEqual(clearCalls, 1)
        XCTAssertEqual(savedSnapshot?.isBlockingEnabled, false)
    }

    func testLiveAuthorizationRevocationWhileIdleReportsRevocationWithoutClearingShields() async {
        let authorizer = MockAuthorizer(state: .approved)
        let shieldEnforcer = MockShieldEnforcer(active: false)
        let coordinator = FocusBlockingCoordinator(
            authorizer: authorizer,
            selectionStore: MockSelectionStore(summary: nonEmptySummary()),
            shieldEnforcer: shieldEnforcer,
            snapshotStore: MockSnapshotStore(snapshot: nil),
            clock: ConstantFocusClock(baseDate)
        )

        _ = await coordinator.refreshAndReconcile()
        let state = await coordinator.handleAuthorizationStatusChanged(.denied)

        XCTAssertEqual(state.authorizationState, .denied)
        XCTAssertFalse(state.isBlockingActive)
        XCTAssertEqual(state.lastReconciliation, .none)
        XCTAssertEqual(state.lastError, .authorizationRevoked)
        let clearCalls = await shieldEnforcer.clearCallCount
        XCTAssertEqual(clearCalls, 0)
    }

    // MARK: - Start / Stop Blocking & Persistence Before Enforcement

    func testStartBlockingRequiresApprovedAuthorization() async {
        let authorizer = MockAuthorizer(state: .denied)
        let shieldEnforcer = MockShieldEnforcer()
        let snapshotStore = MockSnapshotStore()
        let coordinator = FocusBlockingCoordinator(
            authorizer: authorizer,
            selectionStore: MockSelectionStore(summary: nonEmptySummary()),
            shieldEnforcer: shieldEnforcer,
            snapshotStore: snapshotStore,
            clock: ConstantFocusClock(baseDate)
        )

        let state = await coordinator.startBlocking()

        XCTAssertFalse(state.isBlockingActive)
        XCTAssertEqual(state.lastError, .authorizationDenied)
        let applyCalls = await shieldEnforcer.applyCallCount
        let saved = await snapshotStore.savedSnapshots
        XCTAssertEqual(applyCalls, 0)
        XCTAssertTrue(saved.isEmpty)
    }

    func testStartBlockingRequiresNonEmptySelection() async {
        let authorizer = MockAuthorizer(state: .approved)
        let shieldEnforcer = MockShieldEnforcer()
        let snapshotStore = MockSnapshotStore()
        let coordinator = FocusBlockingCoordinator(
            authorizer: authorizer,
            selectionStore: MockSelectionStore(summary: .empty()),
            shieldEnforcer: shieldEnforcer,
            snapshotStore: snapshotStore,
            clock: ConstantFocusClock(baseDate)
        )

        let state = await coordinator.startBlocking()

        XCTAssertFalse(state.isBlockingActive)
        XCTAssertEqual(state.lastError, .emptyAppSelection)
        let applyCalls = await shieldEnforcer.applyCallCount
        let saved = await snapshotStore.savedSnapshots
        XCTAssertEqual(applyCalls, 0)
        XCTAssertTrue(saved.isEmpty)
    }

    func testStartBlockingPersistsSnapshotBeforeApplyingShields() async {
        let recorder = EventRecorder()
        let authorizer = MockAuthorizer(state: .approved)
        let selectionStore = MockSelectionStore(summary: nonEmptySummary())
        let shieldEnforcer = MockShieldEnforcer(active: false, recorder: recorder)
        let snapshotStore = MockSnapshotStore(snapshot: nil, recorder: recorder)
        let coordinator = FocusBlockingCoordinator(
            authorizer: authorizer,
            selectionStore: selectionStore,
            shieldEnforcer: shieldEnforcer,
            snapshotStore: snapshotStore,
            clock: ConstantFocusClock(baseDate)
        )

        let state = await coordinator.startBlocking()

        XCTAssertTrue(state.isBlockingActive)
        XCTAssertEqual(state.blockingStartedAt, baseDate)
        XCTAssertEqual(state.lastReconciliation, .none)
        XCTAssertNil(state.lastError)

        let events = await recorder.events
        XCTAssertEqual(events, ["saveSnapshot(active)", "applyShields"])
    }

    func testStartBlockingDoesNotApplyShieldsWhenSnapshotPersistenceFails() async {
        let recorder = EventRecorder()
        let authorizer = MockAuthorizer(state: .approved)
        let shieldEnforcer = MockShieldEnforcer(active: false, recorder: recorder)
        let snapshotStore = MockSnapshotStore(snapshot: nil, recorder: recorder)
        await snapshotStore.enqueueSaveError(StubError(message: "App Group write denied"))
        let coordinator = FocusBlockingCoordinator(
            authorizer: authorizer,
            selectionStore: MockSelectionStore(summary: nonEmptySummary()),
            shieldEnforcer: shieldEnforcer,
            snapshotStore: snapshotStore,
            clock: ConstantFocusClock(baseDate)
        )

        let state = await coordinator.startBlocking()

        XCTAssertFalse(state.isBlockingActive)
        XCTAssertEqual(state.lastError, .persistenceFailed("App Group write denied"))
        let events = await recorder.events
        XCTAssertEqual(events, ["saveSnapshot(active)"])
        let applyCalls = await shieldEnforcer.applyCallCount
        XCTAssertEqual(applyCalls, 0)
    }

    func testStartBlockingRollsBackSnapshotWhenApplyShieldsFails() async {
        let recorder = EventRecorder()
        let authorizer = MockAuthorizer(state: .approved)
        let shieldEnforcer = MockShieldEnforcer(active: false, recorder: recorder)
        await shieldEnforcer.setApplyError(StubError(message: "ManagedSettings store error"))
        let snapshotStore = MockSnapshotStore(snapshot: nil, recorder: recorder)
        let coordinator = FocusBlockingCoordinator(
            authorizer: authorizer,
            selectionStore: MockSelectionStore(summary: nonEmptySummary()),
            shieldEnforcer: shieldEnforcer,
            snapshotStore: snapshotStore,
            clock: ConstantFocusClock(baseDate)
        )

        let state = await coordinator.startBlocking()

        XCTAssertFalse(state.isBlockingActive)
        XCTAssertNil(state.blockingStartedAt)
        XCTAssertEqual(state.lastError, .enforcementFailed("ManagedSettings store error"))

        let events = await recorder.events
        XCTAssertEqual(events, ["saveSnapshot(active)", "applyShields", "saveSnapshot(inactive)"])
        let persistedSnapshot = await snapshotStore.snapshot
        XCTAssertEqual(persistedSnapshot?.isBlockingEnabled, false)
    }

    func testStartBlockingIsIdempotentWhenAlreadyActiveAndShielded() async {
        let recorder = EventRecorder()
        let authorizer = MockAuthorizer(state: .approved)
        let shieldEnforcer = MockShieldEnforcer(active: false, recorder: recorder)
        let snapshotStore = MockSnapshotStore(snapshot: nil, recorder: recorder)
        let coordinator = FocusBlockingCoordinator(
            authorizer: authorizer,
            selectionStore: MockSelectionStore(summary: nonEmptySummary()),
            shieldEnforcer: shieldEnforcer,
            snapshotStore: snapshotStore,
            clock: ConstantFocusClock(baseDate)
        )

        let first = await coordinator.startBlocking()
        let second = await coordinator.startBlocking()

        XCTAssertTrue(first.isBlockingActive)
        XCTAssertEqual(first, second)
        let events = await recorder.events
        XCTAssertEqual(events, ["saveSnapshot(active)", "applyShields"])
    }

    func testStopBlockingPersistsInactiveSnapshotAndClearsShieldsIdempotently() async {
        let recorder = EventRecorder()
        let authorizer = MockAuthorizer(state: .approved)
        let shieldEnforcer = MockShieldEnforcer(active: true, recorder: recorder)
        let snapshotStore = MockSnapshotStore(
            snapshot: .active(startedAt: baseDate, updatedAt: baseDate, selectionSummary: nonEmptySummary()),
            recorder: recorder
        )
        let coordinator = FocusBlockingCoordinator(
            authorizer: authorizer,
            selectionStore: MockSelectionStore(summary: nonEmptySummary()),
            shieldEnforcer: shieldEnforcer,
            snapshotStore: snapshotStore,
            clock: ConstantFocusClock(baseDate.addingTimeInterval(120))
        )

        let firstStop = await coordinator.stopBlocking()
        let secondStop = await coordinator.stopBlocking()

        XCTAssertFalse(firstStop.isBlockingActive)
        XCTAssertNil(firstStop.blockingStartedAt)
        XCTAssertNil(firstStop.lastError)
        XCTAssertFalse(secondStop.isBlockingActive)
        XCTAssertNil(secondStop.lastError)

        let events = await recorder.events
        XCTAssertEqual(events, [
            "saveSnapshot(inactive)",
            "clearShields",
            "saveSnapshot(inactive)",
            "clearShields",
        ])
    }

    func testStopBlockingStillClearsShieldsWhenSnapshotSaveFails() async {
        let authorizer = MockAuthorizer(state: .approved)
        let shieldEnforcer = MockShieldEnforcer(active: true)
        let snapshotStore = MockSnapshotStore(
            snapshot: .active(startedAt: baseDate, updatedAt: baseDate, selectionSummary: nonEmptySummary())
        )
        await snapshotStore.enqueueSaveError(StubError(message: "Container unavailable"))
        let coordinator = FocusBlockingCoordinator(
            authorizer: authorizer,
            selectionStore: MockSelectionStore(summary: nonEmptySummary()),
            shieldEnforcer: shieldEnforcer,
            snapshotStore: snapshotStore,
            clock: ConstantFocusClock(baseDate)
        )

        let state = await coordinator.stopBlocking()

        XCTAssertFalse(state.isBlockingActive)
        XCTAssertEqual(state.lastError, .persistenceFailed("Container unavailable"))
        let shieldsActive = await shieldEnforcer.hasActiveShields()
        XCTAssertFalse(shieldsActive)
    }

    // MARK: - Force-Quit / Relaunch Reconciliation

    func testReconcileClearsShieldsAndSnapshotWhenAuthorizationRevoked() async {
        let authorizer = MockAuthorizer(state: .denied)
        let shieldEnforcer = MockShieldEnforcer(active: true)
        let snapshotStore = MockSnapshotStore(
            snapshot: .active(startedAt: baseDate, updatedAt: baseDate, selectionSummary: nonEmptySummary())
        )
        let coordinator = FocusBlockingCoordinator(
            authorizer: authorizer,
            selectionStore: MockSelectionStore(summary: nonEmptySummary()),
            shieldEnforcer: shieldEnforcer,
            snapshotStore: snapshotStore,
            clock: ConstantFocusClock(baseDate.addingTimeInterval(300))
        )

        let state = await coordinator.refreshAndReconcile()

        XCTAssertEqual(state.authorizationState, .denied)
        XCTAssertFalse(state.isBlockingActive)
        XCTAssertNil(state.blockingStartedAt)
        XCTAssertEqual(state.lastReconciliation, .clearedAfterAuthorizationRevocation)
        XCTAssertEqual(state.lastError, .authorizationRevoked)

        let shieldsActive = await shieldEnforcer.hasActiveShields()
        let saved = await snapshotStore.snapshot
        XCTAssertFalse(shieldsActive)
        XCTAssertEqual(saved?.isBlockingEnabled, false)
    }

    func testReconcileClearsShieldsWhenSnapshotActiveButSelectionEmpty() async {
        let authorizer = MockAuthorizer(state: .approved)
        let shieldEnforcer = MockShieldEnforcer(active: true)
        let snapshotStore = MockSnapshotStore(
            snapshot: .active(startedAt: baseDate, updatedAt: baseDate, selectionSummary: nonEmptySummary())
        )
        let coordinator = FocusBlockingCoordinator(
            authorizer: authorizer,
            selectionStore: MockSelectionStore(summary: .empty(at: baseDate)),
            shieldEnforcer: shieldEnforcer,
            snapshotStore: snapshotStore,
            clock: ConstantFocusClock(baseDate.addingTimeInterval(300))
        )

        let state = await coordinator.refreshAndReconcile()

        XCTAssertFalse(state.isBlockingActive)
        XCTAssertEqual(state.lastReconciliation, .clearedBecauseSelectionEmpty)
        XCTAssertNil(state.lastError)

        let shieldsActive = await shieldEnforcer.hasActiveShields()
        let saved = await snapshotStore.snapshot
        XCTAssertFalse(shieldsActive)
        XCTAssertEqual(saved?.isBlockingEnabled, false)
    }

    func testReconcileReappliesShieldsWhenSnapshotActiveAndShieldsMissing() async {
        let authorizer = MockAuthorizer(state: .approved)
        let shieldEnforcer = MockShieldEnforcer(active: false)
        let snapshotStore = MockSnapshotStore(
            snapshot: .active(startedAt: baseDate, updatedAt: baseDate, selectionSummary: nonEmptySummary())
        )
        let coordinator = FocusBlockingCoordinator(
            authorizer: authorizer,
            selectionStore: MockSelectionStore(summary: nonEmptySummary()),
            shieldEnforcer: shieldEnforcer,
            snapshotStore: snapshotStore,
            clock: ConstantFocusClock(baseDate.addingTimeInterval(300))
        )

        let state = await coordinator.refreshAndReconcile()

        XCTAssertTrue(state.isBlockingActive)
        XCTAssertEqual(state.blockingStartedAt, baseDate)
        XCTAssertEqual(state.lastReconciliation, .reappliedShields)
        XCTAssertNil(state.lastError)

        let shieldsActive = await shieldEnforcer.hasActiveShields()
        let applyCalls = await shieldEnforcer.applyCallCount
        XCTAssertTrue(shieldsActive)
        XCTAssertEqual(applyCalls, 1)
    }

    func testReconcileClearsStaleShieldsWhenSnapshotInactiveOrMissing() async {
        let authorizer = MockAuthorizer(state: .approved)
        let shieldEnforcer = MockShieldEnforcer(active: true)
        let snapshotStore = MockSnapshotStore(snapshot: nil)
        let coordinator = FocusBlockingCoordinator(
            authorizer: authorizer,
            selectionStore: MockSelectionStore(summary: nonEmptySummary()),
            shieldEnforcer: shieldEnforcer,
            snapshotStore: snapshotStore,
            clock: ConstantFocusClock(baseDate)
        )

        let state = await coordinator.refreshAndReconcile()

        XCTAssertFalse(state.isBlockingActive)
        XCTAssertNil(state.blockingStartedAt)
        XCTAssertEqual(state.lastReconciliation, .clearedStaleShields)
        XCTAssertNil(state.lastError)

        let shieldsActive = await shieldEnforcer.hasActiveShields()
        XCTAssertFalse(shieldsActive)
    }

    func testReconcileNoOpWhenPersistedAndActualStatesMatch() async {
        let authorizer = MockAuthorizer(state: .approved)
        let shieldEnforcer = MockShieldEnforcer(active: true)
        let snapshotStore = MockSnapshotStore(
            snapshot: .active(startedAt: baseDate, updatedAt: baseDate, selectionSummary: nonEmptySummary())
        )
        let coordinator = FocusBlockingCoordinator(
            authorizer: authorizer,
            selectionStore: MockSelectionStore(summary: nonEmptySummary()),
            shieldEnforcer: shieldEnforcer,
            snapshotStore: snapshotStore,
            clock: ConstantFocusClock(baseDate.addingTimeInterval(60))
        )

        let state = await coordinator.refreshAndReconcile()

        XCTAssertTrue(state.isBlockingActive)
        XCTAssertEqual(state.blockingStartedAt, baseDate)
        XCTAssertEqual(state.lastReconciliation, .none)
        XCTAssertNil(state.lastError)

        let applyCalls = await shieldEnforcer.applyCallCount
        let clearCalls = await shieldEnforcer.clearCallCount
        XCTAssertEqual(applyCalls, 0)
        XCTAssertEqual(clearCalls, 0)
    }

    func testReconcileDoesNotClearBlockingWhenSelectionLoadFails() async {
        let authorizer = MockAuthorizer(state: .approved)
        let selectionStore = MockSelectionStore(summary: nonEmptySummary())
        await selectionStore.setLoadError(StubError(message: "Selection file unreadable"))
        let shieldEnforcer = MockShieldEnforcer(active: true)
        let snapshotStore = MockSnapshotStore(
            snapshot: .active(startedAt: baseDate, updatedAt: baseDate, selectionSummary: nonEmptySummary())
        )
        let coordinator = FocusBlockingCoordinator(
            authorizer: authorizer,
            selectionStore: selectionStore,
            shieldEnforcer: shieldEnforcer,
            snapshotStore: snapshotStore,
            clock: ConstantFocusClock(baseDate)
        )

        let state = await coordinator.refreshAndReconcile()

        XCTAssertTrue(state.isBlockingActive)
        XCTAssertEqual(state.lastReconciliation, .none)
        XCTAssertEqual(state.lastError, .persistenceFailed("Selection file unreadable"))
        let clearCalls = await shieldEnforcer.clearCallCount
        XCTAssertEqual(clearCalls, 0)
    }

    // MARK: - Selection Changes While Blocking

    func testHandleSelectionDidChangeWhileActiveReappliesShieldsImmediately() async {
        let recorder = EventRecorder()
        let authorizer = MockAuthorizer(state: .approved)
        let selectionStore = MockSelectionStore(summary: nonEmptySummary(apps: 1, categories: 0))
        let shieldEnforcer = MockShieldEnforcer(active: true, recorder: recorder)
        let snapshotStore = MockSnapshotStore(
            snapshot: .active(startedAt: baseDate, updatedAt: baseDate, selectionSummary: nonEmptySummary(apps: 1, categories: 0)),
            recorder: recorder
        )
        let laterDate = baseDate.addingTimeInterval(90)
        let coordinator = FocusBlockingCoordinator(
            authorizer: authorizer,
            selectionStore: selectionStore,
            shieldEnforcer: shieldEnforcer,
            snapshotStore: snapshotStore,
            clock: ConstantFocusClock(laterDate)
        )

        // Same count (1 app) still represents a potential token swap and must re-apply shields.
        let swappedSummary = LocalSelectionSummary(
            applicationCount: 1,
            categoryCount: 0,
            webDomainCount: 0,
            updatedAt: laterDate
        )
        let state = await coordinator.handleSelectionDidChange(swappedSummary)

        XCTAssertTrue(state.isBlockingActive)
        XCTAssertEqual(state.blockingStartedAt, baseDate)
        XCTAssertEqual(state.selectionSummary, swappedSummary)
        XCTAssertEqual(state.lastReconciliation, .reappliedShields)
        XCTAssertNil(state.lastError)

        let events = await recorder.events
        XCTAssertEqual(events, ["saveSnapshot(active)", "applyShields"])
    }

    func testHandleSelectionDidChangeToEmptyWhileActiveClearsShieldsAndStopsBlocking() async {
        let authorizer = MockAuthorizer(state: .approved)
        let shieldEnforcer = MockShieldEnforcer(active: true)
        let snapshotStore = MockSnapshotStore(
            snapshot: .active(startedAt: baseDate, updatedAt: baseDate, selectionSummary: nonEmptySummary())
        )
        let coordinator = FocusBlockingCoordinator(
            authorizer: authorizer,
            selectionStore: MockSelectionStore(summary: .empty(at: baseDate)),
            shieldEnforcer: shieldEnforcer,
            snapshotStore: snapshotStore,
            clock: ConstantFocusClock(baseDate.addingTimeInterval(90))
        )

        let empty = LocalSelectionSummary.empty(at: baseDate.addingTimeInterval(90))
        let state = await coordinator.handleSelectionDidChange(empty)

        XCTAssertFalse(state.isBlockingActive)
        XCTAssertNil(state.blockingStartedAt)
        XCTAssertTrue(state.selectionSummary.isEmpty)
        XCTAssertEqual(state.lastReconciliation, .clearedBecauseSelectionEmpty)
        XCTAssertNil(state.lastError)

        let shieldsActive = await shieldEnforcer.hasActiveShields()
        let saved = await snapshotStore.snapshot
        XCTAssertFalse(shieldsActive)
        XCTAssertEqual(saved?.isBlockingEnabled, false)
    }

    func testClearSelectionWhileBlockingClearsStoreShieldsAndSnapshot() async {
        let authorizer = MockAuthorizer(state: .approved)
        let selectionStore = MockSelectionStore(summary: nonEmptySummary())
        let shieldEnforcer = MockShieldEnforcer(active: true)
        let snapshotStore = MockSnapshotStore(
            snapshot: .active(startedAt: baseDate, updatedAt: baseDate, selectionSummary: nonEmptySummary())
        )
        let coordinator = FocusBlockingCoordinator(
            authorizer: authorizer,
            selectionStore: selectionStore,
            shieldEnforcer: shieldEnforcer,
            snapshotStore: snapshotStore,
            clock: ConstantFocusClock(baseDate.addingTimeInterval(30))
        )

        let state = await coordinator.clearSelection()

        XCTAssertFalse(state.isBlockingActive)
        XCTAssertTrue(state.selectionSummary.isEmpty)
        XCTAssertEqual(state.lastReconciliation, .clearedBecauseSelectionEmpty)
        XCTAssertNil(state.lastError)

        let clearStoreCalls = await selectionStore.clearCallCount
        let shieldsActive = await shieldEnforcer.hasActiveShields()
        XCTAssertEqual(clearStoreCalls, 1)
        XCTAssertFalse(shieldsActive)
    }

    func testHandleSelectionDidChangeWhileInactiveDoesNotTouchShields() async {
        let authorizer = MockAuthorizer(state: .approved)
        let shieldEnforcer = MockShieldEnforcer(active: false)
        let snapshotStore = MockSnapshotStore(snapshot: nil)
        let coordinator = FocusBlockingCoordinator(
            authorizer: authorizer,
            selectionStore: MockSelectionStore(summary: nonEmptySummary()),
            shieldEnforcer: shieldEnforcer,
            snapshotStore: snapshotStore,
            clock: ConstantFocusClock(baseDate)
        )

        let updated = nonEmptySummary(apps: 4, categories: 2)
        let state = await coordinator.handleSelectionDidChange(updated)

        XCTAssertFalse(state.isBlockingActive)
        XCTAssertEqual(state.selectionSummary, updated)
        XCTAssertEqual(state.lastReconciliation, .none)
        XCTAssertNil(state.lastError)

        let applyCalls = await shieldEnforcer.applyCallCount
        let clearCalls = await shieldEnforcer.clearCallCount
        XCTAssertEqual(applyCalls, 0)
        XCTAssertEqual(clearCalls, 0)
    }
}

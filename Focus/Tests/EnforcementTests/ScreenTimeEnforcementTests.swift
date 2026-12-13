import FamilyControls
import FocusCore
import ManagedSettings
import XCTest
@testable import FocusiOS

/// Exercises the real file-backed persistence together with the real `FocusBlockingCoordinator`.
/// Real Screen Time shielding can only be verified on a physical iPhone; that test is skipped on Simulator.
final class ScreenTimeEnforcementTests: XCTestCase {
    private var baseDirectory: URL!

    override func setUpWithError() throws {
        baseDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("FocusEnforcementTests-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: baseDirectory)
    }

    private struct FixedSelectionStore: AppSelectionPersisting {
        let summary: LocalSelectionSummary
        func loadSelectionSummary() async throws -> (summary: LocalSelectionSummary, storage: StorageLocation) {
            (summary, .appGroup(identifier: "group.dev.sadhana.focus"))
        }
        func clearSelection() async throws {}
    }

    private actor RecordingShields: ShieldEnforcing {
        private(set) var active = false
        private(set) var applyCount = 0
        func applyShields() async throws { applyCount += 1; active = true }
        func clearShields() async throws { active = false }
        func hasActiveShields() async -> Bool { active }
        func setActive(_ value: Bool) { active = value }
    }

    private struct StaticAuthorizer: FamilyControlsAuthorizing {
        let state: AuthorizationState
        func currentAuthorizationState() async -> AuthorizationState { state }
        func requestIndividualAuthorization() async throws -> AuthorizationState { state }
        func authorizationStateStream() -> AsyncStream<AuthorizationState> {
            AsyncStream { $0.finish() }
        }
    }

    private func makeCoordinator(
        authorization: AuthorizationState,
        summary: LocalSelectionSummary,
        shields: RecordingShields,
        container: AppGroupContainer
    ) -> FocusBlockingCoordinator {
        FocusBlockingCoordinator(
            authorizer: StaticAuthorizer(state: authorization),
            selectionStore: FixedSelectionStore(summary: summary),
            shieldEnforcer: shields,
            snapshotStore: FileEnforcementSnapshotStore(container: container),
            clock: FixedClock()
        )
    }

    private var container: AppGroupContainer {
        AppGroupContainer(
            injectedDirectory: baseDirectory,
            storageLocation: .appGroup(identifier: "group.dev.sadhana.focus")
        )
    }

    func testStartBlockingPersistsActiveSnapshotToDisk() async throws {
        let shields = RecordingShields()
        let coordinator = makeCoordinator(
            authorization: .approved, summary: makeSummary(apps: 2), shields: shields, container: container
        )
        let state = await coordinator.startBlocking()
        XCTAssertTrue(state.isBlockingActive)
        XCTAssertNil(state.lastError)

        let onDisk = try await FileEnforcementSnapshotStore(container: container).loadSnapshot()
        XCTAssertEqual(onDisk?.isBlockingEnabled, true)
        XCTAssertEqual(onDisk?.startedAt, FixedClock().now)
        XCTAssertEqual(onDisk?.selectionSummary.applicationCount, 2)
    }

    func testRelaunchReappliesShieldsFromPersistedSnapshot() async throws {
        let firstShields = RecordingShields()
        let firstLaunch = makeCoordinator(
            authorization: .approved, summary: makeSummary(apps: 1), shields: firstShields, container: container
        )
        _ = await firstLaunch.startBlocking()

        // A new process: fresh coordinator and shield state, same files on disk.
        let secondShields = RecordingShields()
        let secondLaunch = makeCoordinator(
            authorization: .approved, summary: makeSummary(apps: 1), shields: secondShields, container: container
        )
        let state = await secondLaunch.refreshAndReconcile()
        XCTAssertTrue(state.isBlockingActive)
        XCTAssertEqual(state.lastReconciliation, .reappliedShields)
        let applied = await secondShields.applyCount
        XCTAssertEqual(applied, 1)
    }

    func testRelaunchAfterRevocationClearsShieldsAndPersistsInactive() async throws {
        let shields = RecordingShields()
        let before = makeCoordinator(
            authorization: .approved, summary: makeSummary(apps: 1), shields: shields, container: container
        )
        _ = await before.startBlocking()

        let after = makeCoordinator(
            authorization: .denied, summary: makeSummary(apps: 1), shields: shields, container: container
        )
        let state = await after.refreshAndReconcile()
        XCTAssertFalse(state.isBlockingActive)
        XCTAssertEqual(state.lastReconciliation, .clearedAfterAuthorizationRevocation)
        let shieldsActive = await shields.active
        XCTAssertFalse(shieldsActive)
        let onDisk = try await FileEnforcementSnapshotStore(container: container).loadSnapshot()
        XCTAssertEqual(onDisk?.isBlockingEnabled, false)
    }

    func testStopBlockingPersistsInactiveSnapshot() async throws {
        let shields = RecordingShields()
        let coordinator = makeCoordinator(
            authorization: .approved, summary: makeSummary(apps: 1), shields: shields, container: container
        )
        _ = await coordinator.startBlocking()
        let state = await coordinator.stopBlocking()
        XCTAssertFalse(state.isBlockingActive)
        let onDisk = try await FileEnforcementSnapshotStore(container: container).loadSnapshot()
        XCTAssertEqual(onDisk?.isBlockingEnabled, false)
        XCTAssertNil(onDisk?.startedAt)
    }

    func testEmptySelectionNeverStartsBlockingOrWritesActiveSnapshot() async throws {
        let shields = RecordingShields()
        let coordinator = makeCoordinator(
            authorization: .approved, summary: .empty(), shields: shields, container: container
        )
        let state = await coordinator.startBlocking()
        XCTAssertFalse(state.isBlockingActive)
        XCTAssertEqual(state.lastError, .emptyAppSelection)
        let onDisk = try await FileEnforcementSnapshotStore(container: container).loadSnapshot()
        XCTAssertNil(onDisk)
    }

    // MARK: - Physical device only

    /// Applies the owner's real saved selection through ManagedSettings and verifies the dedicated store reflects it.
    /// Never runs on Simulator: Screen Time shielding cannot be verified there, so no result is fabricated.
    @MainActor
    func testRealManagedSettingsShieldingOnPhysicalDevice() async throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("Real Screen Time blocking requires a physical iPhone; skipped on Simulator.")
        #else
        guard AuthorizationCenter.shared.authorizationStatus != .notDetermined,
              AuthorizationCenter.shared.authorizationStatus != .denied else {
            throw XCTSkip("Authorize Screen Time in the Focus app on this iPhone first.")
        }
        let selectionStore = LocalFamilySelectionStore(container: AppGroupContainer.resolve())
        let saved = try await selectionStore.loadSelectionSummary()
        guard !saved.summary.isEmpty else {
            throw XCTSkip("Choose at least one app in the Focus app on this iPhone first.")
        }

        let service = ManagedSettingsShieldService(
            selectionStore: selectionStore,
            storeName: "focus.tests.device"
        )
        try await service.applyShields()
        let activeAfterApply = await service.hasActiveShields()
        XCTAssertTrue(activeAfterApply)
        try await service.applyShields()
        let activeAfterSecondApply = await service.hasActiveShields()
        XCTAssertTrue(activeAfterSecondApply, "applyShields must be idempotent")

        try await service.clearShields()
        let activeAfterClear = await service.hasActiveShields()
        XCTAssertFalse(activeAfterClear)
        #endif
    }

    @MainActor
    func testSimulatorFlagMatchesBuildEnvironment() {
        #if targetEnvironment(simulator)
        XCTAssertTrue(AppEnvironment.isSimulator)
        #else
        XCTAssertFalse(AppEnvironment.isSimulator)
        #endif
    }
}

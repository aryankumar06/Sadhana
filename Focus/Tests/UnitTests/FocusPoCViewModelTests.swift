import FocusCore
import XCTest
@testable import FocusiOS

@MainActor
final class FocusPoCViewModelTests: XCTestCase {
    private struct Harness {
        let viewModel: FocusPoCViewModel
        let authorizer: TestAuthorizer
        let selectionStore: TestSelectionStore
        let shields: TestShieldEnforcer
        let snapshots: InMemorySnapshotStore
    }

    private func makeHarness(
        authorization: AuthorizationState = .notDetermined,
        requestResult: Result<AuthorizationState, any Error> = .success(.approved),
        simulator: Bool = false
    ) -> Harness {
        let authorizer = TestAuthorizer(state: authorization, requestResult: requestResult)
        let selectionStore = TestSelectionStore()
        let shields = TestShieldEnforcer()
        let snapshots = InMemorySnapshotStore()
        let coordinator = FocusBlockingCoordinator(
            authorizer: authorizer,
            selectionStore: selectionStore,
            shieldEnforcer: shields,
            snapshotStore: snapshots,
            clock: FixedClock()
        )
        let viewModel = FocusPoCViewModel(
            coordinator: coordinator,
            authorizer: authorizer,
            selectionStore: selectionStore,
            isRunningOnSimulator: simulator
        )
        return Harness(
            viewModel: viewModel,
            authorizer: authorizer,
            selectionStore: selectionStore,
            shields: shields,
            snapshots: snapshots
        )
    }

    private func waitUntil(
        _ description: String,
        timeout: Duration = .seconds(3),
        condition: @MainActor () -> Bool
    ) async throws {
        let deadline = ContinuousClock.now.advanced(by: timeout)
        while !condition() {
            if ContinuousClock.now > deadline {
                XCTFail("Timed out waiting for: \(description)")
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    func testInitialStateIsInactiveAndUnauthorizedWithHints() {
        let harness = makeHarness()
        let viewModel = harness.viewModel
        XCTAssertFalse(viewModel.isBlockingActive)
        XCTAssertFalse(viewModel.canStartBlocking)
        XCTAssertFalse(viewModel.canChooseApps)
        XCTAssertEqual(viewModel.startBlockingHint, "Authorize Screen Time first.")
        XCTAssertNil(viewModel.errorMessage)
    }

    func testRequestAuthorizationApprovedEnablesPickerButNotBlocking() async {
        let harness = makeHarness()
        await harness.viewModel.requestAuthorization()
        XCTAssertTrue(harness.viewModel.isAuthorized)
        XCTAssertTrue(harness.viewModel.canChooseApps)
        XCTAssertFalse(harness.viewModel.canStartBlocking)
        XCTAssertEqual(
            harness.viewModel.startBlockingHint,
            "Choose at least one app, category, or website first."
        )
        let requestCount = await harness.authorizer.requestCount
        XCTAssertEqual(requestCount, 1)
    }

    func testDeniedAuthorizationSurfacesExplicitError() async {
        let harness = makeHarness(requestResult: .success(.denied))
        await harness.viewModel.requestAuthorization()
        XCTAssertEqual(harness.viewModel.authorizationState, .denied)
        XCTAssertEqual(harness.viewModel.error, .authorizationDenied)
        XCTAssertNotNil(harness.viewModel.errorMessage)
        XCTAssertFalse(harness.viewModel.canChooseApps)
    }

    func testThrownAuthorizationErrorIsDisplayed() async {
        let harness = makeHarness(requestResult: .failure(FocusError.authorizationUnavailable("No Screen Time here")))
        await harness.viewModel.requestAuthorization()
        XCTAssertEqual(harness.viewModel.error, .authorizationUnavailable("No Screen Time here"))
        XCTAssertEqual(harness.viewModel.authorizationState, .unavailable(reason: "No Screen Time here"))
    }

    func testClosingPickerPersistsSelectionAndEnablesStart() async {
        let harness = makeHarness()
        await harness.viewModel.requestAuthorization()
        await harness.selectionStore.setSummaryForNextSave(makeSummary(apps: 2, categories: 1, domains: 3))

        harness.viewModel.presentPicker()
        XCTAssertTrue(harness.viewModel.isPickerPresented)
        harness.viewModel.isPickerPresented = false
        await harness.viewModel.waitForPendingSelectionCommit()

        let saveCount = await harness.selectionStore.saveCount
        XCTAssertEqual(saveCount, 1)
        XCTAssertEqual(harness.viewModel.selectionSummary.applicationCount, 2)
        XCTAssertEqual(harness.viewModel.selectionSummary.categoryCount, 1)
        XCTAssertEqual(harness.viewModel.selectionSummary.webDomainCount, 3)
        XCTAssertTrue(harness.viewModel.canStartBlocking)
        XCTAssertNil(harness.viewModel.startBlockingHint)
        XCTAssertEqual(harness.viewModel.storageDescription, "App Group (\(AppGroupContainer.appGroupIdentifier))")
    }

    func testPickerCannotOpenBeforeAuthorization() {
        let harness = makeHarness()
        harness.viewModel.presentPicker()
        XCTAssertFalse(harness.viewModel.isPickerPresented)
    }

    func testStartAndStopBlockingPersistsIntentAndTogglesShields() async {
        let harness = makeHarness()
        await harness.viewModel.requestAuthorization()
        await harness.selectionStore.setSummaryForNextSave(makeSummary(apps: 1))
        await harness.viewModel.commitSelection()

        await harness.viewModel.startBlocking()
        XCTAssertTrue(harness.viewModel.isBlockingActive)
        XCTAssertNotNil(harness.viewModel.blockingStartedAt)
        XCTAssertTrue(harness.viewModel.canStopBlocking)
        XCTAssertFalse(harness.viewModel.canStartBlocking)
        let appliedSnapshot = await harness.snapshots.snapshot
        XCTAssertEqual(appliedSnapshot?.isBlockingEnabled, true)
        let applyCount = await harness.shields.applyCount
        XCTAssertEqual(applyCount, 1)

        await harness.viewModel.stopBlocking()
        XCTAssertFalse(harness.viewModel.isBlockingActive)
        let stoppedSnapshot = await harness.snapshots.snapshot
        XCTAssertEqual(stoppedSnapshot?.isBlockingEnabled, false)
        let shieldsActive = await harness.shields.active
        XCTAssertFalse(shieldsActive)
    }

    func testStartWithEmptySelectionShowsEmptySelectionError() async {
        let harness = makeHarness(authorization: .approved)
        await harness.viewModel.startBlocking()
        XCTAssertFalse(harness.viewModel.isBlockingActive)
        XCTAssertEqual(harness.viewModel.error, .emptyAppSelection)
        let applyCount = await harness.shields.applyCount
        XCTAssertEqual(applyCount, 0)
    }

    func testClearSelectionStopsActiveBlocking() async {
        let harness = makeHarness()
        await harness.viewModel.requestAuthorization()
        await harness.selectionStore.setSummaryForNextSave(makeSummary(apps: 1))
        await harness.viewModel.commitSelection()
        await harness.viewModel.startBlocking()
        XCTAssertTrue(harness.viewModel.isBlockingActive)

        await harness.viewModel.clearSelection()
        XCTAssertFalse(harness.viewModel.isBlockingActive)
        XCTAssertFalse(harness.viewModel.hasSelection)
        let shieldsActive = await harness.shields.active
        XCTAssertFalse(shieldsActive)
    }

    func testLiveAuthorizationRevocationClearsActiveBlocking() async throws {
        let harness = makeHarness()
        await harness.viewModel.requestAuthorization()
        await harness.selectionStore.setSummaryForNextSave(makeSummary(apps: 1))
        await harness.viewModel.commitSelection()
        await harness.viewModel.startBlocking()
        XCTAssertTrue(harness.viewModel.isBlockingActive)

        harness.viewModel.startObservingAuthorization()
        await harness.authorizer.simulateExternalChange(to: .denied)

        try await waitUntil("blocking cleared after revocation") {
            !harness.viewModel.isBlockingActive
        }
        XCTAssertEqual(harness.viewModel.authorizationState, .denied)
        XCTAssertEqual(harness.viewModel.error, .authorizationRevoked)
        let shieldsActive = await harness.shields.active
        XCTAssertFalse(shieldsActive)
        harness.viewModel.stopObservingAuthorization()
    }

    func testSceneActivationReappliesPersistedBlockingWhenShieldsAreMissing() async {
        let harness = makeHarness(authorization: .approved)
        await harness.selectionStore.setSummaryForNextSave(makeSummary(apps: 1))
        await harness.viewModel.commitSelection()
        await harness.viewModel.startBlocking()
        // Simulate the system dropping shields while the app was not running.
        try? await harness.shields.clearShields()

        await harness.viewModel.onSceneBecameActive()
        XCTAssertTrue(harness.viewModel.isBlockingActive)
        XCTAssertEqual(harness.viewModel.state.lastReconciliation, .reappliedShields)
        let shieldsActive = await harness.shields.active
        XCTAssertTrue(shieldsActive)
        harness.viewModel.stopObservingAuthorization()
    }

    func testSimulatorFlagIsExposedForHonestNotice() {
        XCTAssertTrue(makeHarness(simulator: true).viewModel.isRunningOnSimulator)
        XCTAssertFalse(makeHarness(simulator: false).viewModel.isRunningOnSimulator)
    }

    func testStorageDescriptionDistinguishesFallbackFromAppGroup() async {
        let harness = makeHarness(authorization: .approved)
        await harness.viewModel.onSceneBecameActive()
        XCTAssertTrue(harness.viewModel.storageDescription.hasPrefix("App Group"))
        XCTAssertFalse(harness.viewModel.isUsingFallbackStorage)
        harness.viewModel.stopObservingAuthorization()
    }
}

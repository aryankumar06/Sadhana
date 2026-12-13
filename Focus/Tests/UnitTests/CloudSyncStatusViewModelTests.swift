import FocusCore
import Foundation
import XCTest
@testable import FocusiOS

@MainActor
final class CloudSyncStatusViewModelTests: XCTestCase {
    func testAppAppearanceStoreMapsSystemLightDarkAndPersistsToUserDefaults() {
        let suiteName = "focus.appearance.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = AppAppearanceStore(defaults: defaults)
        XCTAssertEqual(store.appearanceMode, .system)
        XCTAssertNil(store.preferredColorScheme)

        store.appearanceMode = .dark
        XCTAssertEqual(store.preferredColorScheme, .dark)

        let reloaded = AppAppearanceStore(defaults: defaults)
        XCTAssertEqual(reloaded.appearanceMode, .dark)
        XCTAssertEqual(reloaded.preferredColorScheme, .dark)

        store.appearanceMode = .light
        XCTAssertEqual(store.preferredColorScheme, .light)
    }

    func testCloudSyncStatusViewModelReportsAllStatesTruthfully() async {
        let coordinator = CloudSyncCoordinator(
            localStore: UnitSyncLocalStore(),
            transport: UnitSyncTransport(),
            stateStore: UnitSyncStateStore()
        )
        let vm = CloudSyncStatusViewModel(coordinator: coordinator)

        let now = Date(timeIntervalSince1970: 1_750_000_000)

        vm.apply(CloudSyncStateSnapshot(status: .idle(lastSyncedAt: now), lastSuccessfulSyncAt: now))
        XCTAssertEqual(vm.status.summaryText, "Synced with iCloud Private Database")
        XCTAssertFalse(vm.isQuotaPaused)

        vm.apply(CloudSyncStateSnapshot(status: .offline(pendingCount: 3), pendingRecordNames: ["a", "b", "c"]))
        XCTAssertEqual(vm.pendingCount, 3)
        XCTAssertEqual(vm.status.summaryText, "Offline — 3 local changes queued")

        vm.apply(CloudSyncStateSnapshot(status: .accountUnavailable(reason: CloudSyncAccountState.noAccount.displayReason)))
        XCTAssertEqual(vm.status.summaryText, "iCloud signed out — local only")

        vm.apply(CloudSyncStateSnapshot(status: .quotaExceeded, isQuotaPaused: true))
        XCTAssertTrue(vm.isQuotaPaused)
        XCTAssertEqual(vm.status.summaryText, "iCloud storage full — uploads paused (local unaffected)")

        await vm.syncNow()
        XCTAssertFalse(vm.isSyncing)
    }
}

private actor UnitSyncLocalStore: CloudSyncLocalStore {
    func fetchPendingUploadRecords() async throws -> [CloudSyncRecordPayload] { [] }
    func fetchAllSyncableRecords(includingDeleted: Bool) async throws -> [CloudSyncRecordPayload] { [] }
    func applyRemoteChanges(changed: [CloudSyncRecordPayload], deletedRecordNames: [String]) async throws {}
    func markRecordsUploaded(_ savedRecords: [CloudSyncRecordPayload]) async throws {}
    func compactConfirmedTombstones(olderThan cutoffDate: Date) async throws {}
}

private actor UnitSyncTransport: CloudKitTransport {
    func checkAccountState() async -> CloudSyncAccountState { .noAccount }
    func ensureZoneExists() async throws {}
    func fetchZoneChanges(since changeTokenData: Data?) async throws -> CloudSyncPullResult { CloudSyncPullResult() }
    func pushRecords(_ records: [CloudSyncRecordPayload]) async throws -> CloudSyncBatchResult { CloudSyncBatchResult() }
}

private actor UnitSyncStateStore: CloudSyncStatePersisting {
    private var snapshot = CloudSyncStateSnapshot()
    func loadState() async throws -> CloudSyncStateSnapshot { snapshot }
    func saveState(_ state: CloudSyncStateSnapshot) async throws { snapshot = state }
}

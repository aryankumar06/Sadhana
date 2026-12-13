import FamilyControls
import FocusCore
import XCTest
@testable import FocusiOS

final class LocalPersistenceIntegrationTests: XCTestCase {
    private var baseDirectory: URL!

    override func setUpWithError() throws {
        baseDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("FocusIntegrationTests-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: baseDirectory)
    }

    private func makeContainer(
        storage: StorageLocation = .appGroup(identifier: "group.dev.sadhana.focus")
    ) -> AppGroupContainer {
        AppGroupContainer(injectedDirectory: baseDirectory, storageLocation: storage)
    }

    // MARK: - AppGroupContainer

    func testContainerWritesAtomicallyCreatesDirectoryAndReadsBack() throws {
        let container = makeContainer()
        XCTAssertNil(try container.read(named: "missing.bin"))

        try container.write(Data("first".utf8), named: "value.bin")
        try container.write(Data("second".utf8), named: "value.bin")
        XCTAssertEqual(try container.read(named: "value.bin"), Data("second".utf8))

        let entries = try FileManager.default.contentsOfDirectory(atPath: baseDirectory.path)
        XCTAssertEqual(entries, ["value.bin"], "Atomic writes must not leave temporary files behind.")
    }

    func testContainerRemoveIsIdempotent() throws {
        let container = makeContainer()
        try container.write(Data([1, 2, 3]), named: "x.bin")
        try container.remove(named: "x.bin")
        XCTAssertNoThrow(try container.remove(named: "x.bin"))
        XCTAssertNil(try container.read(named: "x.bin"))
    }

    func testResolvedContainerReportsStorageTruthfully() {
        let container = AppGroupContainer.resolve(groupIdentifier: "group.dev.sadhana.focus.integration-test-unprovisioned")
        switch container.storageLocation {
        case .appGroup(let identifier):
            XCTAssertEqual(identifier, "group.dev.sadhana.focus.integration-test-unprovisioned")
            XCTAssertEqual(container.directoryURL.lastPathComponent, AppGroupContainer.appGroupDirectoryName)
        case .localFallback(let reason):
            XCTAssertFalse(reason.isEmpty)
            XCTAssertEqual(container.directoryURL.lastPathComponent, AppGroupContainer.fallbackDirectoryName)
            XCTAssertTrue(container.directoryURL.path.contains("Application Support"))
        }
    }

    // MARK: - FileEnforcementSnapshotStore

    func testSnapshotRoundTripsAsJSONAndClears() async throws {
        let store = FileEnforcementSnapshotStore(container: makeContainer())
        let initial = try await store.loadSnapshot()
        XCTAssertNil(initial)

        let snapshot = EnforcementSnapshot.active(
            startedAt: Date(timeIntervalSince1970: 1_700_000_123.456),
            updatedAt: Date(timeIntervalSince1970: 1_700_000_456.789),
            selectionSummary: makeSummary(apps: 3, categories: 1, domains: 2)
        )
        let location = try await store.saveSnapshot(snapshot)
        XCTAssertEqual(location, .appGroup(identifier: "group.dev.sadhana.focus"))

        let loaded = try await store.loadSnapshot()
        XCTAssertEqual(loaded, snapshot)

        let raw = try Data(contentsOf: baseDirectory.appendingPathComponent("enforcement-snapshot.json"))
        XCTAssertNotNil(try JSONSerialization.jsonObject(with: raw) as? [String: Any])

        try await store.clearSnapshot()
        let cleared = try await store.loadSnapshot()
        XCTAssertNil(cleared)
        try await store.clearSnapshot()
    }

    func testCorruptSnapshotSurfacesPersistenceError() async throws {
        let container = makeContainer()
        try container.write(Data("not json".utf8), named: FileEnforcementSnapshotStore.fileName)
        let store = FileEnforcementSnapshotStore(container: container)
        do {
            _ = try await store.loadSnapshot()
            XCTFail("Expected a persistence error")
        } catch let error as FocusError {
            guard case .persistenceFailed = error else {
                return XCTFail("Unexpected error \(error)")
            }
        }
    }

    func testSnapshotStoreReportsFallbackLocationTruthfully() async throws {
        let store = FileEnforcementSnapshotStore(
            container: makeContainer(storage: .localFallback(reason: "App Group unavailable"))
        )
        let snapshot = EnforcementSnapshot.inactive(updatedAt: Date(timeIntervalSince1970: 10), selectionSummary: .empty())
        let location = try await store.saveSnapshot(snapshot)
        XCTAssertEqual(location, .localFallback(reason: "App Group unavailable"))
    }

    // MARK: - LocalFamilySelectionStore

    func testMissingSelectionLoadsAsEmpty() async throws {
        let store = LocalFamilySelectionStore(container: makeContainer())
        let selection = try await store.loadSelection()
        XCTAssertTrue(selection.applicationTokens.isEmpty)
        let loaded = try await store.loadSelectionSummary()
        XCTAssertTrue(loaded.summary.isEmpty)
        XCTAssertEqual(loaded.storage, .appGroup(identifier: "group.dev.sadhana.focus"))
    }

    func testSaveSelectionWritesPlistAndSummaryAndReloads() async throws {
        let clock = FixedClock(Date(timeIntervalSince1970: 1_700_000_999))
        let store = LocalFamilySelectionStore(container: makeContainer(), clock: clock)

        let saved = try await store.saveSelection(FamilyActivitySelection())
        XCTAssertTrue(saved.summary.isEmpty)
        XCTAssertEqual(saved.summary.updatedAt, clock.now)

        XCTAssertTrue(FileManager.default.fileExists(
            atPath: baseDirectory.appendingPathComponent("selection.plist").path
        ))
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: baseDirectory.appendingPathComponent("selection-summary.json").path
        ))

        let plistData = try Data(contentsOf: baseDirectory.appendingPathComponent("selection.plist"))
        XCTAssertNoThrow(try PropertyListSerialization.propertyList(from: plistData, options: [], format: nil))

        let reloaded = try await store.loadSelection()
        XCTAssertEqual(reloaded, FamilyActivitySelection())
        let summary = try await store.loadSelectionSummary()
        XCTAssertEqual(summary.summary.updatedAt, clock.now)
    }

    func testClearSelectionRemovesFilesAndIsIdempotent() async throws {
        let store = LocalFamilySelectionStore(container: makeContainer())
        _ = try await store.saveSelection(FamilyActivitySelection())
        try await store.clearSelection()
        try await store.clearSelection()
        XCTAssertFalse(FileManager.default.fileExists(
            atPath: baseDirectory.appendingPathComponent("selection.plist").path
        ))
        let summary = try await store.loadSelectionSummary()
        XCTAssertTrue(summary.summary.isEmpty)
    }

    func testCorruptSelectionSurfacesErrorWithoutLeakingPayload() async throws {
        let container = makeContainer()
        try container.write(Data("SECRET-TOKEN-BYTES".utf8), named: LocalFamilySelectionStore.selectionFileName)
        let store = LocalFamilySelectionStore(container: container)
        do {
            _ = try await store.loadSelection()
            XCTFail("Expected a persistence error")
        } catch let error as FocusError {
            guard case .persistenceFailed(let message) = error else {
                return XCTFail("Unexpected error \(error)")
            }
            XCTAssertFalse(message.contains("SECRET-TOKEN-BYTES"))
        }
    }

    func testShieldServiceRefusesEmptySelectionWithoutTouchingDefaultStore() async throws {
        let selectionStore = LocalFamilySelectionStore(container: makeContainer())
        let service = ManagedSettingsShieldService(
            selectionStore: selectionStore,
            storeName: "focus.tests.integration"
        )
        do {
            try await service.applyShields()
            XCTFail("Expected emptyAppSelection")
        } catch {
            XCTAssertEqual(error as? FocusError, .emptyAppSelection)
        }
        let hasShields = await service.hasActiveShields()
        XCTAssertFalse(hasShields)
        try await service.clearShields()
        try await service.clearShields()
    }
}

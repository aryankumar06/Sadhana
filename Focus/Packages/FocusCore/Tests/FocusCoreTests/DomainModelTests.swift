import FocusCore
import Foundation
import XCTest

final class DomainModelTests: XCTestCase {
    func testAuthorizationStateIsAuthorizedAndCodableRoundTrip() throws {
        let cases: [AuthorizationState] = [
            .notDetermined,
            .approved,
            .denied,
            .unavailable(reason: "Simulator unsupported"),
            .failed(message: "System error"),
        ]

        XCTAssertFalse(AuthorizationState.notDetermined.isAuthorized)
        XCTAssertTrue(AuthorizationState.approved.isAuthorized)
        XCTAssertFalse(AuthorizationState.denied.isAuthorized)
        XCTAssertFalse(AuthorizationState.unavailable(reason: "x").isAuthorized)
        XCTAssertFalse(AuthorizationState.failed(message: "y").isAuthorized)

        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        for value in cases {
            let encoded = try encoder.encode(value)
            let decoded = try decoder.decode(AuthorizationState.self, from: encoded)
            XCTAssertEqual(decoded, value)
        }
    }

    func testLocalSelectionSummaryCountsClampingAndCodable() throws {
        let empty = LocalSelectionSummary.empty()
        XCTAssertEqual(empty.totalSelectedCount, 0)
        XCTAssertTrue(empty.isEmpty)
        XCTAssertEqual(empty.updatedAt, .distantPast)

        let timestamp = Date(timeIntervalSince1970: 1_700_000_123)
        let clamped = LocalSelectionSummary(
            applicationCount: -2,
            categoryCount: 3,
            webDomainCount: -1,
            updatedAt: timestamp
        )
        XCTAssertEqual(clamped.applicationCount, 0)
        XCTAssertEqual(clamped.categoryCount, 3)
        XCTAssertEqual(clamped.webDomainCount, 0)
        XCTAssertEqual(clamped.totalSelectedCount, 3)
        XCTAssertFalse(clamped.isEmpty)

        let encoded = try JSONEncoder().encode(clamped)
        let decoded = try JSONDecoder().decode(LocalSelectionSummary.self, from: encoded)
        XCTAssertEqual(decoded, clamped)
    }

    func testEnforcementSnapshotSchemaVersionAndCodable() throws {
        let now = Date(timeIntervalSince1970: 1_700_000_500)
        let summary = LocalSelectionSummary(
            applicationCount: 2,
            categoryCount: 1,
            webDomainCount: 0,
            updatedAt: now
        )
        let snapshot = EnforcementSnapshot.active(
            startedAt: now,
            updatedAt: now,
            selectionSummary: summary
        )

        XCTAssertEqual(snapshot.schemaVersion, 1)
        XCTAssertEqual(EnforcementSnapshot.currentSchemaVersion, 1)
        XCTAssertTrue(snapshot.isBlockingEnabled)
        XCTAssertEqual(snapshot.startedAt, now)

        let encoded = try JSONEncoder().encode(snapshot)
        let decoded = try JSONDecoder().decode(EnforcementSnapshot.self, from: encoded)
        XCTAssertEqual(decoded, snapshot)
    }

    func testStorageLocationCodableRoundTrip() throws {
        let locations: [StorageLocation] = [
            .appGroup(identifier: "group.dev.sadhana.focus"),
            .localFallback(reason: "App Group container unavailable"),
        ]
        for location in locations {
            let encoded = try JSONEncoder().encode(location)
            let decoded = try JSONDecoder().decode(StorageLocation.self, from: encoded)
            XCTAssertEqual(decoded, location)
        }
    }

    func testFocusErrorDescriptionsUsePersonalSingleOwnerVocabulary() {
        let errors: [FocusError] = [
            .authorizationDenied,
            .authorizationRevoked,
            .authorizationUnavailable("Unsupported device"),
            .authorizationFailed("IPC timeout"),
            .emptyAppSelection,
            .persistenceFailed("Disk full"),
            .enforcementFailed("Store rejected"),
        ]

        let forbiddenTerms = ["family", "child", "parent", "guardian"]
        for error in errors {
            let description = (error.errorDescription ?? "").lowercased()
            XCTAssertFalse(description.isEmpty)
            for term in forbiddenTerms {
                XCTAssertFalse(
                    description.contains(term),
                    "Unexpected term '\(term)' in error description: \(description)"
                )
            }
        }
    }

    func testFocusPoCStateInitialAndSystemClock() {
        let initial = FocusPoCState.initial
        XCTAssertEqual(initial.authorizationState, .notDetermined)
        XCTAssertTrue(initial.selectionSummary.isEmpty)
        XCTAssertFalse(initial.isBlockingActive)
        XCTAssertNil(initial.blockingStartedAt)
        XCTAssertNil(initial.selectionStorage)
        XCTAssertEqual(initial.lastReconciliation, .none)
        XCTAssertNil(initial.lastError)

        let clock = SystemFocusClock()
        XCTAssertLessThan(abs(clock.now.timeIntervalSinceNow), 5.0)
    }

    func testResolvedBundlePrefixSupportsConfigurableTargetsAndDefaultsCleanly() {
        XCTAssertEqual(CloudSyncConstants.resolvedBundlePrefix(from: "com.example.focus.ios"), "com.example.focus")
        XCTAssertEqual(CloudSyncConstants.resolvedBundlePrefix(from: "com.example.focus.mac"), "com.example.focus")
        XCTAssertEqual(
            CloudSyncConstants.resolvedBundlePrefix(from: "com.example.focus.ios.watchkitapp.widgets"),
            "com.example.focus"
        )
        XCTAssertEqual(CloudSyncConstants.resolvedBundlePrefix(from: "com.apple.dt.xctest.tool"), "dev.sadhana.focus")
        XCTAssertEqual(CloudSyncConstants.resolvedBundlePrefix(from: nil), "dev.sadhana.focus")
        XCTAssertEqual(CloudSyncConstants.defaultContainerIdentifier, "iCloud.dev.sadhana.focus")
    }
}

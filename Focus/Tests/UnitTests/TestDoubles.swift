import FamilyControls
import FocusCore
import Foundation
@testable import FocusiOS

struct FixedClock: FocusClock {
    let now: Date
    init(_ date: Date = Date(timeIntervalSince1970: 1_700_000_000)) { now = date }
}

actor TestAuthorizer: FamilyControlsAuthorizing {
    private var state: AuthorizationState
    private var requestResult: Result<AuthorizationState, any Error>
    private(set) var requestCount = 0
    private let stream: AsyncStream<AuthorizationState>
    private let continuation: AsyncStream<AuthorizationState>.Continuation

    init(
        state: AuthorizationState = .notDetermined,
        requestResult: Result<AuthorizationState, any Error> = .success(.approved)
    ) {
        self.state = state
        self.requestResult = requestResult
        let (stream, continuation) = AsyncStream<AuthorizationState>.makeStream()
        self.stream = stream
        self.continuation = continuation
    }

    func currentAuthorizationState() async -> AuthorizationState { state }

    func requestIndividualAuthorization() async throws -> AuthorizationState {
        requestCount += 1
        switch requestResult {
        case .success(let next):
            state = next
            return next
        case .failure(let error):
            throw error
        }
    }

    nonisolated func authorizationStateStream() -> AsyncStream<AuthorizationState> { stream }

    /// Simulates a live change made outside the app (for example the owner removing access in Settings).
    func simulateExternalChange(to newState: AuthorizationState) {
        state = newState
        continuation.yield(newState)
    }
}

actor TestSelectionStore: FamilySelectionStoring {
    private var summary: LocalSelectionSummary
    private let storage: StorageLocation
    private var summaryForNextSave: LocalSelectionSummary
    private(set) var saveCount = 0

    init(
        summary: LocalSelectionSummary = .empty(),
        storage: StorageLocation = .appGroup(identifier: AppGroupContainer.appGroupIdentifier)
    ) {
        self.summary = summary
        self.summaryForNextSave = summary
        self.storage = storage
    }

    /// The picker's opaque tokens cannot be fabricated in tests, so tests dictate the summary the next save produces.
    func setSummaryForNextSave(_ newSummary: LocalSelectionSummary) {
        summaryForNextSave = newSummary
    }

    func loadSelectionSummary() async throws -> (summary: LocalSelectionSummary, storage: StorageLocation) {
        (summary, storage)
    }

    func clearSelection() async throws {
        summary = .empty()
        summaryForNextSave = .empty()
    }

    func loadSelection() async throws -> FamilyActivitySelection { FamilyActivitySelection() }

    func saveSelection(
        _ selection: FamilyActivitySelection
    ) async throws -> (summary: LocalSelectionSummary, storage: StorageLocation) {
        saveCount += 1
        summary = summaryForNextSave
        return (summary, storage)
    }
}

actor TestShieldEnforcer: ShieldEnforcing {
    private(set) var active = false
    private(set) var applyCount = 0
    private(set) var clearCount = 0

    func applyShields() async throws {
        applyCount += 1
        active = true
    }

    func clearShields() async throws {
        clearCount += 1
        active = false
    }

    func hasActiveShields() async -> Bool { active }
}

actor InMemorySnapshotStore: EnforcementSnapshotStoring {
    private(set) var snapshot: EnforcementSnapshot?

    func loadSnapshot() async throws -> EnforcementSnapshot? { snapshot }

    func saveSnapshot(_ snapshot: EnforcementSnapshot) async throws -> StorageLocation {
        self.snapshot = snapshot
        return .appGroup(identifier: AppGroupContainer.appGroupIdentifier)
    }

    func clearSnapshot() async throws { snapshot = nil }
}

func makeSummary(apps: Int = 0, categories: Int = 0, domains: Int = 0) -> LocalSelectionSummary {
    LocalSelectionSummary(
        applicationCount: apps,
        categoryCount: categories,
        webDomainCount: domains,
        updatedAt: Date(timeIntervalSince1970: 1_700_000_000)
    )
}

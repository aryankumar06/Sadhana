import FocusCore
import Foundation

struct StubError: Error, LocalizedError, Sendable {
    let message: String
    var errorDescription: String? { message }
}

struct ConstantFocusClock: FocusClock {
    let now: Date

    init(_ date: Date = Date(timeIntervalSince1970: 1_700_000_000)) {
        self.now = date
    }
}

actor EventRecorder {
    private(set) var events: [String] = []

    func record(_ event: String) {
        events.append(event)
    }
}

actor MockAuthorizer: FamilyControlsAuthorizing {
    var state: AuthorizationState
    var requestResult: Result<AuthorizationState, any Error>
    private(set) var requestCount = 0

    init(
        state: AuthorizationState = .notDetermined,
        requestResult: Result<AuthorizationState, any Error> = .success(.approved)
    ) {
        self.state = state
        self.requestResult = requestResult
    }

    func setState(_ newState: AuthorizationState) {
        self.state = newState
    }

    func setRequestResult(_ result: Result<AuthorizationState, any Error>) {
        self.requestResult = result
    }

    func currentAuthorizationState() async -> AuthorizationState {
        state
    }

    func requestIndividualAuthorization() async throws -> AuthorizationState {
        requestCount += 1
        switch requestResult {
        case let .success(nextState):
            state = nextState
            return nextState
        case let .failure(error):
            throw error
        }
    }

    nonisolated func authorizationStateStream() -> AsyncStream<AuthorizationState> {
        AsyncStream { continuation in
            continuation.finish()
        }
    }
}

actor MockSelectionStore: AppSelectionPersisting {
    var summary: LocalSelectionSummary
    var storage: StorageLocation
    var loadError: (any Error)?
    var clearError: (any Error)?
    private(set) var clearCallCount = 0

    init(
        summary: LocalSelectionSummary = .empty(),
        storage: StorageLocation = .appGroup(identifier: "group.dev.sadhana.focus")
    ) {
        self.summary = summary
        self.storage = storage
    }

    func setSummary(_ newSummary: LocalSelectionSummary) {
        self.summary = newSummary
    }

    func setLoadError(_ error: (any Error)?) {
        self.loadError = error
    }

    func setClearError(_ error: (any Error)?) {
        self.clearError = error
    }

    func loadSelectionSummary() async throws -> (summary: LocalSelectionSummary, storage: StorageLocation) {
        if let loadError {
            throw loadError
        }
        return (summary, storage)
    }

    func clearSelection() async throws {
        clearCallCount += 1
        if let clearError {
            throw clearError
        }
        summary = .empty()
    }
}

actor MockShieldEnforcer: ShieldEnforcing {
    var active: Bool
    var applyError: (any Error)?
    var clearError: (any Error)?
    private(set) var applyCallCount = 0
    private(set) var clearCallCount = 0
    private let recorder: EventRecorder?

    init(active: Bool = false, recorder: EventRecorder? = nil) {
        self.active = active
        self.recorder = recorder
    }

    func setActive(_ isActive: Bool) {
        self.active = isActive
    }

    func setApplyError(_ error: (any Error)?) {
        self.applyError = error
    }

    func setClearError(_ error: (any Error)?) {
        self.clearError = error
    }

    func applyShields() async throws {
        applyCallCount += 1
        await recorder?.record("applyShields")
        if let applyError {
            throw applyError
        }
        active = true
    }

    func clearShields() async throws {
        clearCallCount += 1
        await recorder?.record("clearShields")
        if let clearError {
            throw clearError
        }
        active = false
    }

    func hasActiveShields() async -> Bool {
        active
    }
}

actor MockSnapshotStore: EnforcementSnapshotStoring {
    var snapshot: EnforcementSnapshot?
    var storage: StorageLocation
    var loadError: (any Error)?
    var saveErrors: [(any Error)?] = []
    private(set) var savedSnapshots: [EnforcementSnapshot] = []
    private(set) var clearCallCount = 0
    private let recorder: EventRecorder?

    init(
        snapshot: EnforcementSnapshot? = nil,
        storage: StorageLocation = .appGroup(identifier: "group.dev.sadhana.focus"),
        recorder: EventRecorder? = nil
    ) {
        self.snapshot = snapshot
        self.storage = storage
        self.recorder = recorder
    }

    func setSnapshot(_ newSnapshot: EnforcementSnapshot?) {
        self.snapshot = newSnapshot
    }

    func setLoadError(_ error: (any Error)?) {
        self.loadError = error
    }

    func enqueueSaveError(_ error: (any Error)?) {
        saveErrors.append(error)
    }

    func loadSnapshot() async throws -> EnforcementSnapshot? {
        if let loadError {
            throw loadError
        }
        return snapshot
    }

    func saveSnapshot(_ snapshot: EnforcementSnapshot) async throws -> StorageLocation {
        let label = snapshot.isBlockingEnabled ? "saveSnapshot(active)" : "saveSnapshot(inactive)"
        await recorder?.record(label)
        if !saveErrors.isEmpty {
            let nextError = saveErrors.removeFirst()
            if let nextError {
                throw nextError
            }
        }
        self.snapshot = snapshot
        savedSnapshots.append(snapshot)
        return storage
    }

    func clearSnapshot() async throws {
        clearCallCount += 1
        snapshot = nil
    }
}

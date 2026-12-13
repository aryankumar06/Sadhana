import Foundation

/// Snapshot of the current Milestone 1 personal authorization, selection, and blocking proof-of-concept state.
public struct FocusPoCState: Sendable, Equatable {
    public let authorizationState: AuthorizationState
    public let selectionSummary: LocalSelectionSummary
    public let isBlockingActive: Bool
    public let blockingStartedAt: Date?
    public let selectionStorage: StorageLocation?
    public let lastReconciliation: EnforcementReconciliationAction
    public let lastError: FocusError?

    public init(
        authorizationState: AuthorizationState = .notDetermined,
        selectionSummary: LocalSelectionSummary = .empty(),
        isBlockingActive: Bool = false,
        blockingStartedAt: Date? = nil,
        selectionStorage: StorageLocation? = nil,
        lastReconciliation: EnforcementReconciliationAction = .none,
        lastError: FocusError? = nil
    ) {
        self.authorizationState = authorizationState
        self.selectionSummary = selectionSummary
        self.isBlockingActive = isBlockingActive
        self.blockingStartedAt = blockingStartedAt
        self.selectionStorage = selectionStorage
        self.lastReconciliation = lastReconciliation
        self.lastError = lastError
    }

    public static let initial = FocusPoCState()
}

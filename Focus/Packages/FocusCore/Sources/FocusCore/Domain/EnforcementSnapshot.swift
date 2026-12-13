import Foundation

/// Persisted local snapshot of the owner's intended enforcement state on this device.
public struct EnforcementSnapshot: Sendable, Equatable, Codable {
    public static let currentSchemaVersion = 1

    public let schemaVersion: Int
    public let isBlockingEnabled: Bool
    public let startedAt: Date?
    public let updatedAt: Date
    public let selectionSummary: LocalSelectionSummary

    public init(
        schemaVersion: Int = EnforcementSnapshot.currentSchemaVersion,
        isBlockingEnabled: Bool,
        startedAt: Date?,
        updatedAt: Date,
        selectionSummary: LocalSelectionSummary
    ) {
        self.schemaVersion = schemaVersion
        self.isBlockingEnabled = isBlockingEnabled
        self.startedAt = startedAt
        self.updatedAt = updatedAt
        self.selectionSummary = selectionSummary
    }

    public static func active(
        startedAt: Date,
        updatedAt: Date,
        selectionSummary: LocalSelectionSummary
    ) -> EnforcementSnapshot {
        EnforcementSnapshot(
            isBlockingEnabled: true,
            startedAt: startedAt,
            updatedAt: updatedAt,
            selectionSummary: selectionSummary
        )
    }

    public static func inactive(
        updatedAt: Date,
        selectionSummary: LocalSelectionSummary
    ) -> EnforcementSnapshot {
        EnforcementSnapshot(
            isBlockingEnabled: false,
            startedAt: nil,
            updatedAt: updatedAt,
            selectionSummary: selectionSummary
        )
    }
}

/// Deterministic action taken while reconciling persisted intent with actual system shield state.
public enum EnforcementReconciliationAction: Sendable, Equatable, Codable {
    case none
    case reappliedShields
    case clearedStaleShields
    case clearedAfterAuthorizationRevocation
    case clearedBecauseSelectionEmpty
}

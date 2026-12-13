import Foundation

/// Port for applying, clearing, and inspecting active ManagedSettings shields on the iPhone.
/// All operations must be idempotent.
public protocol ShieldEnforcing: Sendable {
    func applyShields() async throws
    func clearShields() async throws
    func hasActiveShields() async -> Bool
}

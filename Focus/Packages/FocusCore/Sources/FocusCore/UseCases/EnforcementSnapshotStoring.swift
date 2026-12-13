import Foundation

/// Port for persisting and loading the local enforcement intent snapshot.
public protocol EnforcementSnapshotStoring: Sendable {
    func loadSnapshot() async throws -> EnforcementSnapshot?
    func saveSnapshot(_ snapshot: EnforcementSnapshot) async throws -> StorageLocation
    func clearSnapshot() async throws
}

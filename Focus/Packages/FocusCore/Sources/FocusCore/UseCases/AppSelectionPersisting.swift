import Foundation

/// Port for reading and clearing the owner's locally persisted app-selection summary.
/// Raw selection tokens remain encapsulated inside the local infrastructure layer.
public protocol AppSelectionPersisting: Sendable {
    func loadSelectionSummary() async throws -> (summary: LocalSelectionSummary, storage: StorageLocation)
    func clearSelection() async throws
}

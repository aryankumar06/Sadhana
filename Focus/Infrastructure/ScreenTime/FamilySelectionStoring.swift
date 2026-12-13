import FamilyControls
import FocusCore
import Foundation

/// Local, device-only persistence of the picker selection. Extends the core summary port with the opaque
/// selection value that only the iOS layer may touch.
protocol FamilySelectionStoring: AppSelectionPersisting {
    func loadSelection() async throws -> FamilyActivitySelection
    func saveSelection(
        _ selection: FamilyActivitySelection
    ) async throws -> (summary: LocalSelectionSummary, storage: StorageLocation)
}

extension LocalFamilySelectionStore: FamilySelectionStoring {}
